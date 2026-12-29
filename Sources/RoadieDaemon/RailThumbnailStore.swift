import AppKit
import CoreGraphics
import Foundation
import os
import RoadieAX
import RoadieCore
import RoadieStages
import ScreenCaptureKit

extension Notification.Name {
    static let roadieThumbnailsDidUpdate = Notification.Name("roadie.thumbnails.didUpdate")
}

/// Cache des vignettes du rail (SPEC-016 FR-024, FR-029, FR-043).
/// - Les vignettes sont réduites à 2x la largeur d'affichage de la carte.
/// - La capture est asynchrone (ScreenCaptureKit) : le rendu ne l'attend jamais et lit seulement le cache.
/// - Sans permission Screen Recording, ou si la capture échoue, la carte affiche l'icône de l'application.
/// - Une capture vide (noire ou transparente) est ignorée.
@MainActor
final class RailThumbnailStore {
    /// Rail et sélecteur réutilisent les mêmes images et le même budget de capture par processus.
    static let shared = RailThumbnailStore(onMissingPermission: {
        EventLog().append(RoadieEvent(type: "rail_screen_recording_missing", details: ["effect": "app_icon_fallback"]))
    })
    /// Incrémenté à chaque nouvelle vignette : le rail l'inclut dans sa signature pour savoir qu'il doit redessiner.
    private(set) var version = 0
    private var revisions: [WindowID: Int] = [:]

    private var images: [WindowID: NSImage] = [:]
    /// Dernière capture nette de chaque fenêtre (vue d’ensemble), gardée quand le rail recapture plus petit.
    /// Affichée tout de suite à l’ouverture suivante ; une capture fraîche la remplace si elle est aussi nette.
    private var detailed: [WindowID: (image: NSImage, at: Date)] = [:]
    /// Durée et capacité maximales des captures nettes non suivies (Lot B / Lot L : maîtrise la RAM au repos).
    private let detailedRetention: TimeInterval = 90
    static let detailedMaxCount = 12
    static let iconsMaxCount = SharedAppIconCache.maxCount
    /// Plafond de pixels des captures de scène/glisser (Lot L : 1,2 Mpx au lieu de 2 Mpx, ~40 % plus rapide sur 4K/5K).
    nonisolated static let sceneCapturePixelBudget: CGFloat = 1_200_000
    private var fallbacks: [WindowID: NSImage] = [:]
    private var signatures: [WindowID: String] = [:]
    private var capturedAt: [WindowID: Date] = [:]
    private var attemptedAt: [WindowID: Date] = [:]
    private var inFlight: Set<WindowID> = []
    private var retainedByOwner: [String: Set<WindowID>] = [:]
    /// Fenêtres ScreenCaptureKit déjà énumérées (SPEC-048 C-01) : un lot ne réénumère tout le
    /// système que si une fenêtre demandée manque. Une fenêtre absente n'est recherchée à nouveau
    /// qu'après `absentRetryInterval` (membres gardés 15 s après fermeture).
    private var shareableWindows: [WindowID: SCWindow] = [:]
    private var sceneDisplays: [SCDisplay] = []
    private var sceneApplications: [SCRunningApplication] = []
    private var sceneCaptureBusy = false
    private var dragCaptureBusy = false
    private var sceneMetadataBusy = false
    private var absentUntil: [WindowID: Date] = [:]
    private let absentRetryInterval: TimeInterval = 5
    private var didLogMissingPermission = false
    private let drmRefreshInterval: TimeInterval = 2
    private let refreshInterval: TimeInterval = 5
    /// Fenêtre parquée sur stage inactive déjà en cache : son rendu GPU ne change pas hors écran,
    /// inutile de solliciter ScreenCaptureKit toutes les 2 à 5 s.
    static let parkedRefreshInterval: TimeInterval = 60
    /// Délai maximal d'une capture ScreenCaptureKit : empêche toute fuite de continuation Swift
    /// (`SWIFT TASK CONTINUATION MISUSE`) ou verrouillage permanent de `inFlight`/`sceneCaptureBusy`
    /// si `replayd`/`WindowServer` abandonne un callback sous forte charge.
    nonisolated static let captureTimeoutSeconds: TimeInterval = 4.0
    private let onMissingPermission: () -> Void

    init(onMissingPermission: @escaping () -> Void = {}) {
        self.onMissingPermission = onMissingPermission
    }

    /// Image à afficher pour chaque membre : vignette en cache, sinon icône de l'application. Ne capture jamais.
    // O(m) - m = nombre de membres demandés.
    func images(for members: [PersistentStageMember]) -> [WindowID: NSImage] {
        var result: [WindowID: NSImage] = [:]
        for member in members {
            invalidateIfAppChanged(member)
            if let image = images[member.windowID] {
                result[member.windowID] = image
            } else if let icon = fallbackIcon(for: member) {
                fallbacks[member.windowID] = icon
                result[member.windowID] = icon
            }
        }
        return result
    }

    func prune(keeping requested: Set<WindowID>, owner: String = "rail") {
        if requested.isEmpty { retainedByOwner.removeValue(forKey: owner) }
        else { retainedByOwner[owner] = requested }
        // O(n) : un consommateur ne purge pas les vignettes encore utilisées par l'autre.
        let ids = retainedByOwner.values.reduce(into: Set<WindowID>()) { $0.formUnion($1) }
        let now = Date()
        detailed = detailed.filter { ids.contains($0.key) || now.timeIntervalSince($0.value.at) < detailedRetention }
        trimDetailedToLimit(keeping: ids)
        revisions = revisions.filter { ids.contains($0.key) }
        images = images.filter { ids.contains($0.key) }
        fallbacks = fallbacks.filter { ids.contains($0.key) }
        // L’application d’une fenêtre reste connue tant que sa capture nette est gardée : sans elle,
        // la réouverture croirait à un changement d’application et effacerait la capture.
        signatures = signatures.filter { ids.contains($0.key) || detailed[$0.key] != nil }
        shareableWindows = shareableWindows.filter { ids.contains($0.key) }
        absentUntil = absentUntil.filter { ids.contains($0.key) }
        capturedAt = capturedAt.filter { ids.contains($0.key) }
        attemptedAt = attemptedAt.filter { ids.contains($0.key) }
    }

    /// Une capture n'invalide que les écrans qui représentent cette fenêtre. O(m).
    func revisionSignature(for ids: [WindowID]) -> String {
        ids.map { "\($0.rawValue):\(revisions[$0, default: 0])" }.joined(separator: ",")
    }

    /// Libère immédiatement les captures haute résolution d'Overview (appelé à la fermeture d'Overview)
    /// pour éviter de retenir jusqu'à 12 tampons Retina pendant 90 s au repos.
    func purgeDetailedCache() {
        detailed.removeAll(keepingCapacity: false)
    }

    func hasCapturedImage(for windowID: WindowID) -> Bool { images[windowID] != nil }

    /// Dernière capture nette et sa date (vue d’ensemble). O(1).
    func detailedImage(for windowID: WindowID) -> (image: NSImage, at: Date)? { detailed[windowID] }

    func cachedImage(for windowID: WindowID) -> NSImage? {
        images[windowID] ?? fallbacks[windowID]
    }

    /// Lance en arrière-plan la capture des vignettes périmées, au plus `budget` fenêtres, les plus anciennes d'abord.
    /// Un seul lot à la fois. Les fenêtres protégées (contenu DRM juste après un changement de focus) sont ignorées.
    // O(m log m) - m = nombre de membres affichés.
    /// `liveFrames` : cadres du relevé courant ; ils fixent les proportions de la capture.
    /// `parkedWindowIDs` : fenêtres déjà parquées hors écran (stage inactive) ; si elles ont déjà
    /// une vignette en cache, leur rafraîchissement est espacé à `parkedRefreshInterval` (60 s).
    /// `ifNarrowerThan` : une vignette en cache moins large que cette valeur (points) est refaite sans
    /// attendre l’intervalle, pour un affichage plus grand. Retourne les fenêtres effectivement lancées.
    @discardableResult
    func requestCaptures(
        for members: [PersistentStageMember],
        protectedWindowIDs: Set<WindowID>,
        liveFrames: [WindowID: Rect],
        displayWidth: CGFloat,
        budget: Int,
        ifNarrowerThan minimumWidth: CGFloat? = nil,
        parkedWindowIDs: Set<WindowID> = [],
        retainDetailed: Bool = true
    ) -> [WindowID] {
        guard budget > 0, inFlight.isEmpty else { return [] }
        let now = Date()
        let congested = !TestEnvironment.isRunningTests && SystemCongestionMonitor.shared.isCongested
        let due = members
            .filter { member in
                guard !protectedWindowIDs.contains(member.windowID) else { return false }
                if congested, images[member.windowID] != nil { return false }
                if let minimumWidth, (images[member.windowID]?.size.width ?? 0) < minimumWidth, inFlight.isEmpty { return true }
                return isDue(member, now: now, isParked: parkedWindowIDs.contains(member.windowID))
            }
            .sorted { lastActivity(of: $0.windowID) < lastActivity(of: $1.windowID) }
            .prefix(budget)
        guard !due.isEmpty else { return [] }
        let ids = due.map(\.windowID)
        let sizes = Dictionary(due.map {
            ($0.windowID, (liveFrames[$0.windowID] ?? $0.frame).cgRect.size)
        }, uniquingKeysWith: { first, _ in first })
        inFlight = Set(ids)
        Task { [weak self] in
            await self?.capture(ids, sizes: sizes, displayWidth: displayWidth, retainDetailed: retainDetailed)
        }
        return ids
    }

    func isDue(_ member: PersistentStageMember, now: Date, isParked: Bool = false) -> Bool {
        if isParked, images[member.windowID] != nil {
            return now.timeIntervalSince(lastActivity(of: member.windowID)) >= Self.parkedRefreshInterval
        }
        let interval = Self.isDRMSensitiveBundle(member.bundleID) ? drmRefreshInterval : refreshInterval
        return now.timeIntervalSince(lastActivity(of: member.windowID)) >= interval
    }

    private func lastActivity(of windowID: WindowID) -> Date {
        max(capturedAt[windowID] ?? .distantPast, attemptedAt[windowID] ?? .distantPast)
    }

    /// Vrai si une fenêtre demandée n'est ni en cache ni en attente après une absence. O(k).
    nonisolated static func needsEnumeration(
        requested ids: [WindowID],
        cached: Set<WindowID>,
        absentUntil: [WindowID: Date],
        now: Date
    ) -> Bool {
        ids.contains { !cached.contains($0) && (absentUntil[$0].map { now >= $0 } ?? true) }
    }

    private func capture(_ ids: [WindowID], sizes: [WindowID: CGSize], displayWidth: CGFloat, retainDetailed: Bool) async {
        defer { inFlight.removeAll() }
        let startedAt = Date()
        ids.forEach { attemptedAt[$0] = startedAt }
        // Preflight sans fenêtre de demande : l'absence de permission est journalisée une seule fois.
        guard CGPreflightScreenCaptureAccess() else {
            if !didLogMissingPermission {
                didLogMissingPermission = true
                onMissingPermission()
            }
            return
        }
        if Self.needsEnumeration(requested: ids, cached: Set(shareableWindows.keys),
                                 absentUntil: absentUntil, now: startedAt) {
            guard let content = await Self.shareableContentBounded() else {
                return
            }
            sceneDisplays = content.displays
            sceneApplications = content.applications
            shareableWindows = Dictionary(
                content.windows.map { (WindowID(rawValue: $0.windowID), $0) },
                uniquingKeysWith: { first, _ in first }
            )
            for id in ids where shareableWindows[id] == nil {
                absentUntil[id] = startedAt.addingTimeInterval(absentRetryInterval)
            }
        }
        // Captures du lot en parallèle : ScreenCaptureKit travaille hors du fil principal, le lot
        // dure autant que la plus lente au lieu de leur somme. Chaque tâche enregistre son image.
        let tasks = ids.compactMap { id -> Task<Void, Never>? in
            guard shareableWindows[id] != nil, let size = sizes[id] else { return nil }
            return Task { @MainActor in
                await self.captureOne(id, size: size, displayWidth: displayWidth, retainDetailed: retainDetailed)
            }
        }
        for task in tasks { await task.value }
    }

    private func captureOne(_ id: WindowID, size: CGSize, displayWidth: CGFloat, retainDetailed: Bool) async {
        guard let window = shareableWindows[id] else { return }
        guard let cgImage = await screenshot(of: window, size: size, displayWidth: displayWidth) else {
            // Fenêtre fermée ou changée : la prochaine demande la recherche à nouveau.
            shareableWindows.removeValue(forKey: id)
            return
        }
        // Contrôle anti-écran-noir et détachement sRGB hors @MainActor : libère la boucle WM/UI
        // pendant le calcul pixel et détache immédiatement l'IOSurface WindowServer.
        guard let detached = await Self.processCapturedImage(cgImage) else { return }
        // Taille en points = pixels / 2 : la vignette garde sa netteté sur un écran Retina.
        let image = NSImage(cgImage: detached, size: NSSize(width: detached.width / 2, height: detached.height / 2))
        images[id] = image
        // Le cache haute définition n'est alimenté que si demandé (Vue d'ensemble / sélecteur),
        // jamais inutilement pour les petites vignettes du rail au repos.
        if retainDetailed, image.size.width >= (detailed[id]?.image.size.width ?? 0) * 0.9 {
            detailed[id] = (image, Date())
            trimDetailedToLimit(keeping: retainedByOwner.values.reduce(into: Set<WindowID>()) { $0.formUnion($1) })
        }
        capturedAt[id] = Date()
        version += 1
        revisions[id] = version
        NotificationCenter.default.post(name: .roadieThumbnailsDidUpdate, object: nil)
    }

    /// Exécute `looksBlank` et `detachedSRGBBitmapCopy()` sur un fil utilitaire (hors `@MainActor`).
    /// Retourne `nil` si la capture est vide/noire.
    nonisolated static func processCapturedImage(_ cgImage: CGImage) async -> CGImage? {
        await Task.detached(priority: .utility) {
            guard !cgImage.looksBlank else { return nil }
            return cgImage.detachedSRGBBitmapCopy() ?? cgImage
        }.value
    }

    private func trimDetailedToLimit(keeping retained: Set<WindowID>) {
        guard detailed.count > Self.detailedMaxCount else { return }
        let overflow = detailed.count - Self.detailedMaxCount
        let victims = detailed
            .sorted { lhs, rhs in
                let lhsRetained = retained.contains(lhs.key)
                let rhsRetained = retained.contains(rhs.key)
                if lhsRetained != rhsRetained { return !lhsRetained }
                return lhs.value.at < rhs.value.at
            }
            .prefix(overflow)
        for (key, _) in victims {
            detailed.removeValue(forKey: key)
        }
    }

    /// Appelé hors bascule, au démarrage et après changement d'écrans.
    func refreshSceneMetadata() async {
        sceneDisplays = []
        guard !sceneMetadataBusy, CGPreflightScreenCaptureAccess() else { return }
        sceneMetadataBusy = true
        defer { sceneMetadataBusy = false }
        guard let content = await Self.shareableContentBounded() else { return }
        sceneDisplays = content.displays; sceneApplications = content.applications
    }

    /// Métadonnées réchauffées par le rail. Pas d'énumération système sur le chemin de bascule.
    /// Un appel SDK encore en vol empêche toute nouvelle capture, même après annulation.
    func captureScene(_ context: StageSceneContext) async -> CGImage? {
        func unavailable(_ reason: String) -> CGImage? {
            EventLog().append(RoadieEvent(type: "effects.scene_capture_unavailable", details: ["reason": reason]))
            return nil
        }
        guard !sceneCaptureBusy else { return unavailable("busy") }
        guard CGPreflightScreenCaptureAccess() else { return unavailable("permission") }
        guard let display = sceneDisplays.first(where: {
                  guard let uuid = CGDisplayCreateUUIDFromDisplayID($0.displayID)?.takeRetainedValue() else { return false }
                  return (CFUUIDCreateString(nil, uuid) as String).caseInsensitiveCompare(context.display.id.rawValue) == .orderedSame
              }) else { return unavailable("metadata") }
        sceneCaptureBusy = true
        defer { sceneCaptureBusy = false }
        let frame = context.frame
        guard frame.width > 0, frame.height > 0 else { return nil }
        let scale = min(2, sqrt(Self.sceneCapturePixelBudget / (frame.width * frame.height)))
        let config = SCStreamConfiguration()
        config.width = max(1, Int(frame.width * scale))
        config.height = max(1, Int(frame.height * scale))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.sRGB
        let bounds = CGDisplayBounds(display.displayID)
        config.sourceRect = frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        config.showsCursor = false; config.scalesToFit = true
        let excluded = sceneApplications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: excluded, exceptingWindows: [])
        guard let raw = await Self.captureImageBounded(contentFilter: filter, configuration: config) else { return nil }
        return await Task.detached(priority: .utility) { raw.detachedSRGBBitmapCopy() ?? raw }.value
    }

    /// Une image initiale par glisser : le ratio du viewport est conservé, même si
    /// le SCWindow en cache porte une ancienne géométrie. Identité CG/PID exacte.
    func captureDragSource(_ source: WindowSnapshot) async -> CGImage? {
        guard !dragCaptureBusy, CGPreflightScreenCaptureAccess(),
              source.frame.width.isFinite, source.frame.height.isFinite,
              source.frame.width > 0, source.frame.height > 0 else { return nil }
        dragCaptureBusy = true
        defer { dragCaptureBusy = false }
        if shareableWindows[source.id]?.owningApplication?.processID != source.pid {
            guard let content = await Self.shareableContentBounded() else { return nil }
            shareableWindows = Dictionary(content.windows.map { (WindowID(rawValue: $0.windowID), $0) }, uniquingKeysWith: { a, _ in a })
        }
        guard let window = shareableWindows[source.id], window.owningApplication?.processID == source.pid,
              source.frame.width > 0, source.frame.height > 0 else { return nil }
        let size = source.frame.cgRect.size
        let scale = min(2, sqrt(Self.sceneCapturePixelBudget / (size.width * size.height)))
        let config = SCStreamConfiguration()
        config.width = max(1, Int(size.width * scale)); config.height = max(1, Int(size.height * scale))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.sRGB
        config.showsCursor = false; config.scalesToFit = true; config.preservesAspectRatio = true
        config.ignoreShadowsSingleWindow = true
        guard let raw = await Self.captureImageBounded(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config) else { return nil }
        return await Task.detached(priority: .utility) { raw.detachedSRGBBitmapCopy() ?? raw }.value
    }

    private func screenshot(of window: SCWindow, size: CGSize, displayWidth: CGFloat) async -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        // Format réel selon macOS : une fenêtre masquée garde parfois un cadre Roadie périmé.
        let real = window.frame.width > 0 && window.frame.height > 0 ? window.frame.size : size
        let pixelWidth = min(displayWidth * 2, real.width * 2)
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int(pixelWidth.rounded()))
        configuration.height = max(1, Int((pixelWidth * real.height / real.width).rounded()))
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.sRGB
        // Sur un écran à 1 pixel par point, la fenêtre est plus petite que le tampon : la mettre à l’échelle
        // au lieu de la déposer dans un coin.
        configuration.scalesToFit = true
        configuration.preservesAspectRatio = true
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        let filter = SCContentFilter(desktopIndependentWindow: window)
        return await Self.captureImageBounded(contentFilter: filter, configuration: configuration)
    }

    private struct UncheckedSendableBox<Value>: @unchecked Sendable {
        let value: Value
    }

    /// Énumération ScreenCaptureKit avec garde-fou temporel (même protection anti-fuite de
    /// continuation que `captureImageBounded`).
    private static func shareableContentBounded(
        timeout: TimeInterval = RailThumbnailStore.captureTimeoutSeconds
    ) async -> SCShareableContent? {
        let box: UncheckedSendableBox<SCShareableContent?> = await withCheckedContinuation { continuation in
            let resumed = OSAllocatedUnfairLock(initialState: false)
            let finish: @Sendable (UncheckedSendableBox<SCShareableContent?>) -> Void = { wrapped in
                let shouldResume = resumed.withLock { already -> Bool in
                    if already { return false }
                    already = true
                    return true
                }
                if shouldResume {
                    continuation.resume(returning: wrapped)
                }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                finish(UncheckedSendableBox(value: nil))
            }
            SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { content, _ in
                finish(UncheckedSendableBox(value: content))
            }
        }
        return box.value
    }

    /// Capture ScreenCaptureKit avec garde-fou temporel : garantit une reprise unique de la
    /// continuation même si `replayd` / `WindowServer` abandonne le callback sous forte charge
    /// (élimine les fuites `SWIFT TASK CONTINUATION MISUSE` et les verrous `inFlight` figés).
    private static func captureImageBounded(
        contentFilter: SCContentFilter,
        configuration: SCStreamConfiguration,
        timeout: TimeInterval = RailThumbnailStore.captureTimeoutSeconds
    ) async -> CGImage? {
        await withCheckedContinuation { continuation in
            let resumed = OSAllocatedUnfairLock(initialState: false)
            let finish: @Sendable (CGImage?) -> Void = { image in
                let shouldResume = resumed.withLock { already -> Bool in
                    if already { return false }
                    already = true
                    return true
                }
                if shouldResume {
                    continuation.resume(returning: image)
                }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                finish(nil)
            }
            SCScreenshotManager.captureImage(contentFilter: contentFilter, configuration: configuration) { image, _ in
                finish(image)
            }
        }
    }

    // Le titre change souvent pour une même fenêtre (prompt de terminal, onglet) : seul le bundle identifie l'application.
    private func invalidateIfAppChanged(_ member: PersistentStageMember) {
        guard signatures[member.windowID] != member.bundleID else { return }
        images.removeValue(forKey: member.windowID)
        detailed.removeValue(forKey: member.windowID)
        fallbacks.removeValue(forKey: member.windowID)
        capturedAt.removeValue(forKey: member.windowID)
        signatures[member.windowID] = member.bundleID
    }

    private func fallbackIcon(for member: PersistentStageMember) -> NSImage? {
        SharedAppIconCache.shared.fallbackCard(for: member.bundleID)
    }

    nonisolated static func isDRMSensitiveBundle(_ bundleID: String) -> Bool {
        [
            "com.apple.Safari",
            "com.google.Chrome",
            "com.microsoft.edgemac",
            "com.brave.Browser",
            "com.operasoftware.Opera",
            "org.mozilla.firefox",
        ].contains(bundleID)
    }
}

extension CGImage {
    /// Copie autonome en sRGB 8 bits BGRA (CPU uniquement) : détache immédiatement les
    /// `IOSurface` ScreenCaptureKit (`PURGE=N`) ainsi que les images parents retenues par `cropping(to:)`.
    func detachedSRGBBitmapCopy() -> CGImage? {
        autoreleasepool {
            guard width > 0, height > 0,
                  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
            else { return nil }
            let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            guard let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return nil }
            context.interpolationQuality = .high
            context.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
            return context.makeImage()
        }
    }

    /// Vrai pour une capture sans contenu utile : quasi transparente, ou presque entièrement noire et uniforme.
    /// Calculé une seule fois, à la capture (jamais au rendu).
    var looksBlank: Bool {
        guard width > 0, height > 0 else { return true }

        let sampleWidth = 32
        let sampleHeight = 32
        let bytesPerPixel = 4
        let bytesPerRow = sampleWidth * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: sampleHeight * bytesPerRow)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &pixels,
                  width: sampleWidth,
                  height: sampleHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return true }

        context.interpolationQuality = .low
        context.draw(self, in: CGRect(x: 0, y: 0, width: sampleWidth, height: sampleHeight))

        var opaqueSamples = 0
        var darkSamples = 0
        var brightSamples = 0
        var totalSamples = 0
        var previousLuma: Int?
        var lumaChanges = 0
        var index = 0
        while index + 3 < pixels.count {
            let r = Int(pixels[index])
            let g = Int(pixels[index + 1])
            let b = Int(pixels[index + 2])
            let alpha = Int(pixels[index + 3])
            if alpha > 8 {
                opaqueSamples += 1
                let luma = (r * 299 + g * 587 + b * 114) / 1000
                if luma < 10 { darkSamples += 1 }
                if luma > 32 { brightSamples += 1 }
                if let previousLuma, abs(previousLuma - luma) > 8 { lumaChanges += 1 }
                previousLuma = luma
            }
            totalSamples += 1
            index += bytesPerPixel
        }
        guard totalSamples > 0 else { return true }
        // Capture transparente : moins de 2 % de pixels visibles.
        if Double(opaqueSamples) / Double(totalSamples) < 0.02 {
            return true
        }
        return Double(darkSamples) / Double(totalSamples) > 0.96
            && Double(brightSamples) / Double(totalSamples) < 0.01
            && lumaChanges < 8
    }
}
