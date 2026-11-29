import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import RoadieAX
import RoadieCore
import UniformTypeIdentifiers
import Vision

// MARK: - Modèles publics (`roadie agent`, Spec 173)

public enum AgentSourceMode: String, Codable, Equatable, Sendable {
    case ax
    case ocr
    case all
}

public enum AgentWindowVisibility: String, Codable, Equatable, Sendable {
    case active
    case inactiveStage = "inactive_stage"
    case offscreen
}

public enum AgentOccurrenceSelection: Equatable, Sendable {
    case index(Int)
    case union
    case all

    public var modeName: String {
        switch self {
        case .index: return "index"
        case .union: return "union"
        case .all: return "all"
        }
    }

    public static func parse(_ raw: String) -> AgentOccurrenceSelection? {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower == "all" { return .all }
        if lower == "union" { return .union }
        if let idx = Int(lower), idx >= 0 { return .index(idx) }
        return nil
    }
}

public struct AgentWindowMeta: Codable, Equatable, Sendable {
    public var windowId: UInt32
    public var appName: String
    public var bundleId: String
    public var title: String
    public var width: Double
    public var height: Double
    public var visibility: AgentWindowVisibility
    public var freshnessWarning: String?

    public init(
        windowId: UInt32,
        appName: String,
        bundleId: String,
        title: String,
        width: Double,
        height: Double,
        visibility: AgentWindowVisibility,
        freshnessWarning: String? = nil
    ) {
        self.windowId = windowId
        self.appName = appName
        self.bundleId = bundleId
        self.title = title
        self.width = width
        self.height = height
        self.visibility = visibility
        self.freshnessWarning = freshnessWarning
    }
}

public struct AgentMatch: Codable, Equatable, Sendable {
    public var index: Int
    public var ref: String
    public var source: String
    public var role: String
    public var text: String
    public var lineText: String
    /// Coordonnées relatives au coin haut-gauche de la fenêtre (`0, 0`).
    public var rect: Rect
    /// Coordonnées globales écran macOS.
    public var screenRect: Rect

    public init(
        index: Int,
        ref: String,
        source: String,
        role: String,
        text: String,
        lineText: String,
        rect: Rect,
        screenRect: Rect
    ) {
        self.index = index
        self.ref = ref
        self.source = source
        self.role = role
        self.text = text
        self.lineText = lineText
        self.rect = rect
        self.screenRect = screenRect
    }
}

public struct AgentReadItem: Codable, Equatable, Sendable {
    public var ref: String
    public var source: String
    public var role: String
    public var text: String
    public var rect: Rect

    public init(ref: String, source: String, role: String, text: String, rect: Rect) {
        self.ref = ref
        self.source = source
        self.role = role
        self.text = text
        self.rect = rect
    }
}

public struct AgentFindResponse: Codable, Equatable, Sendable {
    public var ok: Bool
    public var error: String?
    public var query: String
    public var window: AgentWindowMeta?
    public var matchCount: Int
    public var matches: [AgentMatch]
    public var elapsedMs: Int

    public init(
        ok: Bool,
        error: String? = nil,
        query: String,
        window: AgentWindowMeta? = nil,
        matchCount: Int = 0,
        matches: [AgentMatch] = [],
        elapsedMs: Int = 0
    ) {
        self.ok = ok
        self.error = error
        self.query = query
        self.window = window
        self.matchCount = matchCount
        self.matches = matches
        self.elapsedMs = elapsedMs
    }
}

public struct AgentReadResponse: Codable, Equatable, Sendable {
    public var ok: Bool
    public var error: String?
    public var window: AgentWindowMeta?
    public var region: Rect?
    public var matchCount: Int?
    public var selectedOccurrence: Int?
    public var otherMatches: [AgentMatch]
    public var itemCount: Int
    public var items: [AgentReadItem]
    public var text: String
    public var elapsedMs: Int

    public init(
        ok: Bool,
        error: String? = nil,
        window: AgentWindowMeta? = nil,
        region: Rect? = nil,
        matchCount: Int? = nil,
        selectedOccurrence: Int? = nil,
        otherMatches: [AgentMatch] = [],
        itemCount: Int = 0,
        items: [AgentReadItem] = [],
        text: String = "",
        elapsedMs: Int = 0
    ) {
        self.ok = ok
        self.error = error
        self.window = window
        self.region = region
        self.matchCount = matchCount
        self.selectedOccurrence = selectedOccurrence
        self.otherMatches = otherMatches
        self.itemCount = itemCount
        self.items = items
        self.text = text
        self.elapsedMs = elapsedMs
    }
}

public struct AgentCaptureOutput: Codable, Equatable, Sendable {
    public var occurrence: Int?
    public var path: String
    public var cropRect: Rect
    public var imageWidth: Int
    public var imageHeight: Int

    public init(occurrence: Int? = nil, path: String, cropRect: Rect, imageWidth: Int, imageHeight: Int) {
        self.occurrence = occurrence
        self.path = path
        self.cropRect = cropRect
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
    }
}

public struct AgentCaptureResponse: Codable, Equatable, Sendable {
    public var ok: Bool
    public var error: String?
    public var window: AgentWindowMeta?
    public var query: String?
    public var matchCount: Int?
    public var selectedOccurrence: Int?
    public var occurrenceMode: String?
    public var outputPath: String?
    public var cropRect: Rect?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var outputs: [AgentCaptureOutput]
    public var otherMatches: [AgentMatch]
    public var elapsedMs: Int

    public init(
        ok: Bool,
        error: String? = nil,
        window: AgentWindowMeta? = nil,
        query: String? = nil,
        matchCount: Int? = nil,
        selectedOccurrence: Int? = nil,
        occurrenceMode: String? = nil,
        outputPath: String? = nil,
        cropRect: Rect? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        outputs: [AgentCaptureOutput] = [],
        otherMatches: [AgentMatch] = [],
        elapsedMs: Int = 0
    ) {
        self.ok = ok
        self.error = error
        self.window = window
        self.query = query
        self.matchCount = matchCount
        self.selectedOccurrence = selectedOccurrence
        self.occurrenceMode = occurrenceMode
        self.outputPath = outputPath
        self.cropRect = cropRect
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.outputs = outputs
        self.otherMatches = otherMatches
        self.elapsedMs = elapsedMs
    }
}

public struct AgentWaitResponse: Codable, Equatable, Sendable {
    public var ok: Bool
    public var matched: Bool
    public var timedOut: Bool
    public var absent: Bool
    public var error: String?
    public var query: String
    public var window: AgentWindowMeta?
    public var attempts: Int
    public var matchCount: Int
    public var matches: [AgentMatch]
    public var elapsedMs: Int

    public init(
        ok: Bool,
        matched: Bool,
        timedOut: Bool,
        absent: Bool = false,
        error: String? = nil,
        query: String,
        window: AgentWindowMeta? = nil,
        attempts: Int = 0,
        matchCount: Int = 0,
        matches: [AgentMatch] = [],
        elapsedMs: Int = 0
    ) {
        self.ok = ok
        self.matched = matched
        self.timedOut = timedOut
        self.absent = absent
        self.error = error
        self.query = query
        self.window = window
        self.attempts = attempts
        self.matchCount = matchCount
        self.matches = matches
        self.elapsedMs = elapsedMs
    }
}

// MARK: - Garde sécurité (liste noire stricte + AXSecureTextField)

public enum AgentSecurityGuard {
    /// Retourne un code d'erreur si la requête doit être refusée avant toute lecture AX ou capture.
    public static func refusalReason(
        config: AgentConfig,
        bundleID: String?,
        appName: String?
    ) -> String? {
        guard config.enabled else { return "agent_disabled" }
        if config.isBlocked(bundleID: bundleID, appName: appName) {
            return "blocked_sensitive_app"
        }
        return nil
    }

    /// Toujours ignorer les champs de mot de passe AX.
    public static func isSecureAXNode(role: String?, subrole: String?) -> Bool {
        role == "AXSecureTextField" || subrole == "AXSecureTextField"
    }
}

// MARK: - Géométrie pure & rognage PNG

public enum AgentVisionGeometry {
    /// Parse `W×H`, `WxH` ou `W,H` (strictement positifs et finis).
    public static func parseSize(_ raw: String) -> CGSize? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "×", with: "x")
        let sep: Character = cleaned.contains("x") ? "x" : ","
        let parts = cleaned.split(separator: sep, omittingEmptySubsequences: false)
        guard parts.count == 2,
              let width = Double(parts[0].trimmingCharacters(in: .whitespaces)),
              let height = Double(parts[1].trimmingCharacters(in: .whitespaces)),
              width.isFinite, height.isFinite, width > 0, height > 0
        else { return nil }
        return CGSize(width: width, height: height)
    }

    /// Parse `X,Y,W,H` en coordonnées relatives à la fenêtre (`W > 0`, `H > 0`).
    public static func parseRect(_ raw: String) -> Rect? {
        let parts = raw.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 4,
              let x = Double(parts[0].trimmingCharacters(in: .whitespaces)),
              let y = Double(parts[1].trimmingCharacters(in: .whitespaces)),
              let w = Double(parts[2].trimmingCharacters(in: .whitespaces)),
              let h = Double(parts[3].trimmingCharacters(in: .whitespaces)),
              x.isFinite, y.isFinite, w.isFinite, h.isFinite, w > 0, h > 0
        else { return nil }
        return Rect(x: x, y: y, width: w, height: h)
    }

    /// Borne un rectangle relatif dans `[0, windowSize.width] × [0, windowSize.height]`.
    public static func clampRect(_ rect: Rect, in windowSize: CGSize) -> Rect {
        let maxW = max(1.0, Double(windowSize.width))
        let maxH = max(1.0, Double(windowSize.height))
        let x1 = min(max(rect.x, 0), maxW)
        let y1 = min(max(rect.y, 0), maxH)
        let x2 = min(max(rect.x + rect.width, x1 + 1), maxW)
        let y2 = min(max(rect.y + rect.height, y1 + 1), maxH)
        let clampedX = min(x1, max(0, maxW - 1))
        let clampedY = min(y1, max(0, maxH - 1))
        return Rect(
            x: clampedX.rounded(),
            y: clampedY.rounded(),
            width: max(1, (x2 - clampedX).rounded()),
            height: max(1, (y2 - clampedY).rounded())
        )
    }

    /// Calcule la zone de rognage autour d'une boîte trouvée (`--box WxH` ou `--pad`/`--pad-x`/`--pad-y`).
    public static func computeCropRect(
        around target: Rect,
        in windowSize: CGSize,
        padX: Double = 160,
        padY: Double = 160,
        box: CGSize? = nil
    ) -> Rect {
        let winW = max(1.0, Double(windowSize.width))
        let winH = max(1.0, Double(windowSize.height))
        if let box {
            let w = min(max(1.0, Double(box.width)), winW)
            let h = min(max(1.0, Double(box.height)), winH)
            let centerX = target.x + target.width / 2
            let centerY = target.y + target.height / 2
            let x = min(max(0, centerX - w / 2), max(0, winW - w))
            let y = min(max(0, centerY - h / 2), max(0, winH - h))
            return Rect(x: x.rounded(), y: y.rounded(), width: w.rounded(), height: h.rounded())
        }
        let px = max(0, padX)
        let py = max(0, padY)
        let raw = Rect(
            x: target.x - px,
            y: target.y - py,
            width: target.width + px * 2,
            height: target.height + py * 2
        )
        return clampRect(raw, in: windowSize)
    }

    /// Rognage exact d'une `CGImage` de fenêtre à partir d'un rectangle en points logiques relatifs.
    /// Gère 1x, 2x Retina et images réduites (`downscale`). Détache toujours le buffer GPU.
    public static func cropImage(_ image: CGImage, windowSize: CGSize, relativeRect: Rect) -> CGImage? {
        let winW = max(1.0, Double(windowSize.width))
        let winH = max(1.0, Double(windowSize.height))
        let clamped = clampRect(relativeRect, in: windowSize)
        let scaleX = Double(image.width) / winW
        let scaleY = Double(image.height) / winH
        let pxX = max(0, Int((clamped.x * scaleX).rounded(.down)))
        let pxY = max(0, Int((clamped.y * scaleY).rounded(.down)))
        let pxW = max(1, min(image.width - pxX, Int((clamped.width * scaleX).rounded(.up))))
        let pxH = max(1, min(image.height - pxY, Int((clamped.height * scaleY).rounded(.up))))
        guard pxW > 0, pxH > 0 else { return nil }
        let pixelRect = CGRect(x: pxX, y: pxY, width: pxW, height: pxH)
        guard let cropped = image.cropping(to: pixelRect) else { return nil }
        return cropped.detachedSRGBBitmapCopy() ?? cropped
    }

    /// Écrit une `CGImage` en PNG vers `path` (crée le dossier parent au besoin).
    public static func writePNG(_ image: CGImage, to path: String) -> Bool {
        let expanded = (path as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: expanded)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }

    /// Dérive les chemins indexés `<base>-0.png`, `<base>-1.png`… pour `--occurrence all`.
    public static func indexedOutputPath(basePath: String, index: Int) -> String {
        let expanded = (basePath as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: expanded)
        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        return url
            .deletingLastPathComponent()
            .appendingPathComponent("\(stem)-\(index).\(ext)")
            .path
    }
}

// MARK: - Fournisseur injectable (tests unitaires + macOS réel)

public struct AgentResolvedWindow: Equatable, Sendable {
    public var windowID: WindowID
    public var pid: pid_t
    public var appName: String
    public var bundleID: String
    public var title: String
    public var frame: Rect
    public var visibility: AgentWindowVisibility
    public var freshnessWarning: String?

    public init(
        windowID: WindowID,
        pid: pid_t,
        appName: String,
        bundleID: String,
        title: String,
        frame: Rect,
        visibility: AgentWindowVisibility,
        freshnessWarning: String? = nil
    ) {
        self.windowID = windowID
        self.pid = pid
        self.appName = appName
        self.bundleID = bundleID
        self.title = title
        self.frame = frame
        self.visibility = visibility
        self.freshnessWarning = freshnessWarning
    }

    public var meta: AgentWindowMeta {
        AgentWindowMeta(
            windowId: windowID.rawValue,
            appName: appName,
            bundleId: bundleID,
            title: title,
            width: frame.width,
            height: frame.height,
            visibility: visibility,
            freshnessWarning: freshnessWarning
        )
    }
}

public struct AgentScannedItem: Equatable, Sendable {
    public var source: String
    public var role: String
    public var text: String
    /// Coordonnées relatives à la fenêtre (`0,0` = coin haut-gauche).
    public var rect: Rect
    /// Boîte précise d'un mot ou d'un sous-segment si connue.
    public var words: [AgentOCRWord]

    public init(source: String, role: String, text: String, rect: Rect, words: [AgentOCRWord] = []) {
        self.source = source
        self.role = role
        self.text = text
        self.rect = rect
        self.words = words
    }
}

public struct AgentOCRWord: Equatable, Sendable {
    public var text: String
    public var normalized: String
    /// Coordonnées relatives à la fenêtre.
    public var rect: Rect

    public init(text: String, normalized: String, rect: Rect) {
        self.text = text
        self.normalized = normalized
        self.rect = rect
    }
}

public protocol AgentVisionProviding: Sendable {
    func agentConfig() -> AgentConfig
    func resolveWindow(windowID: WindowID?) -> AgentResolvedWindow?
    func scanAX(window: AgentResolvedWindow) -> [AgentScannedItem]
    func captureImage(window: AgentResolvedWindow) -> CGImage?
    func recognizeOCR(image: CGImage, window: AgentResolvedWindow) -> [AgentScannedItem]
    func recordEvent(action: String, windowID: UInt32?, visibility: String?, elapsedMs: Int, ok: Bool, error: String?)
}

// MARK: - Service métier (`find`, `read`, `capture`, `wait`)

public struct AgentVisionService: Sendable {
    private let provider: any AgentVisionProviding

    public init(provider: any AgentVisionProviding) {
        self.provider = provider
    }

    public init(service: SnapshotService = SnapshotService()) {
        self.provider = LiveAgentVisionProvider(service: service)
    }

    // MARK: - Find

    public func find(
        query: String,
        windowID: WindowID?,
        source: AgentSourceMode = .all,
        limit: Int = 50
    ) -> AgentFindResponse {
        let started = CFAbsoluteTimeGetCurrent()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return AgentFindResponse(ok: false, error: "empty_query", query: query, elapsedMs: elapsedMs(since: started))
        }
        guard let window = resolveAndAuthorize(windowID: windowID, action: "find", started: started) else {
            let reason = refusalOrNotFound(windowID: windowID)
            return AgentFindResponse(ok: false, error: reason, query: trimmed, elapsedMs: elapsedMs(since: started))
        }
        let matches = collectMatches(query: trimmed, in: window, source: source, limit: max(1, min(200, limit)))
        let ms = elapsedMs(since: started)
        provider.recordEvent(action: "find", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: true, error: nil)
        return AgentFindResponse(
            ok: true,
            query: trimmed,
            window: window.meta,
            matchCount: matches.count,
            matches: matches,
            elapsedMs: ms
        )
    }

    // MARK: - Read

    public func read(
        windowID: WindowID?,
        source: AgentSourceMode = .all,
        rect: Rect? = nil,
        around: String? = nil,
        occurrence: Int = 0,
        padX: Double = 160,
        padY: Double = 160,
        box: CGSize? = nil,
        limit: Int = 200
    ) -> AgentReadResponse {
        let started = CFAbsoluteTimeGetCurrent()
        guard let window = resolveAndAuthorize(windowID: windowID, action: "read", started: started) else {
            let reason = refusalOrNotFound(windowID: windowID)
            return AgentReadResponse(ok: false, error: reason, elapsedMs: elapsedMs(since: started))
        }

        var filterRegion: Rect? = rect.map { AgentVisionGeometry.clampRect($0, in: window.frame.cgRect.size) }
        var matchCount: Int?
        var selectedOccurrence: Int?
        var otherMatches: [AgentMatch] = []

        if let around, !around.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let matches = collectMatches(query: around, in: window, source: source, limit: 100)
            matchCount = matches.count
            guard !matches.isEmpty else {
                let ms = elapsedMs(since: started)
                provider.recordEvent(action: "read", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: false, error: "text_not_found")
                return AgentReadResponse(
                    ok: false,
                    error: "text_not_found",
                    window: window.meta,
                    matchCount: 0,
                    elapsedMs: ms
                )
            }
            guard occurrence >= 0 && occurrence < matches.count else {
                let ms = elapsedMs(since: started)
                return AgentReadResponse(
                    ok: false,
                    error: "occurrence_out_of_range",
                    window: window.meta,
                    matchCount: matches.count,
                    otherMatches: matches,
                    elapsedMs: ms
                )
            }
            selectedOccurrence = occurrence
            let chosen = matches[occurrence]
            otherMatches = matches.filter { $0.index != occurrence }
            filterRegion = AgentVisionGeometry.computeCropRect(
                around: chosen.rect,
                in: window.frame.cgRect.size,
                padX: padX,
                padY: padY,
                box: box
            )
        }

        let items = collectItems(in: window, source: source)
        let filtered: [AgentScannedItem]
        if let region = filterRegion {
            let regionRect = region.cgRect
            filtered = items.filter { item in
                let r = item.rect.cgRect
                return r.intersects(regionRect)
            }
        } else {
            filtered = items
        }

        let capped = Array(filtered.prefix(max(1, min(500, limit))))
        let readItems = capped.enumerated().map { idx, item in
            AgentReadItem(
                ref: "\(item.source):\(idx)",
                source: item.source,
                role: item.role,
                text: item.text,
                rect: item.rect
            )
        }
        let joinedText = deduplicatedLines(from: readItems.map(\.text)).joined(separator: "\n")
        let ms = elapsedMs(since: started)
        provider.recordEvent(action: "read", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: true, error: nil)
        return AgentReadResponse(
            ok: true,
            window: window.meta,
            region: filterRegion,
            matchCount: matchCount,
            selectedOccurrence: selectedOccurrence,
            otherMatches: otherMatches,
            itemCount: readItems.count,
            items: readItems,
            text: joinedText,
            elapsedMs: ms
        )
    }

    // MARK: - Capture (scalpel)

    public func capture(
        windowID: WindowID?,
        outPath: String? = nil,
        rect: Rect? = nil,
        around: String? = nil,
        occurrence: AgentOccurrenceSelection = .index(0),
        padX: Double = 160,
        padY: Double = 160,
        box: CGSize? = nil,
        source: AgentSourceMode = .all
    ) -> AgentCaptureResponse {
        let started = CFAbsoluteTimeGetCurrent()
        guard let window = resolveAndAuthorize(windowID: windowID, action: "capture", started: started) else {
            let reason = refusalOrNotFound(windowID: windowID)
            return AgentCaptureResponse(ok: false, error: reason, query: around, elapsedMs: elapsedMs(since: started))
        }
        guard let windowImage = provider.captureImage(window: window) else {
            let ms = elapsedMs(since: started)
            provider.recordEvent(action: "capture", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: false, error: "capture_unavailable")
            return AgentCaptureResponse(
                ok: false,
                error: "capture_unavailable",
                window: window.meta,
                query: around,
                elapsedMs: ms
            )
        }

        let baseOutputPath = outPath ?? defaultTempCapturePath(windowID: window.windowID.rawValue)
        let windowSize = window.frame.cgRect.size

        var targets: [(occurrence: Int?, cropRect: Rect, path: String)] = []
        var matchCount: Int?
        var selectedOccurrence: Int?
        var occurrenceMode: String?
        var otherMatches: [AgentMatch] = []

        if let around, !around.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let matches = collectMatches(
                query: around,
                in: window,
                source: source,
                limit: 100,
                preloadedImage: windowImage
            )
            matchCount = matches.count
            occurrenceMode = occurrence.modeName
            guard !matches.isEmpty else {
                let ms = elapsedMs(since: started)
                provider.recordEvent(action: "capture", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: false, error: "text_not_found")
                return AgentCaptureResponse(
                    ok: false,
                    error: "text_not_found",
                    window: window.meta,
                    query: around,
                    matchCount: 0,
                    occurrenceMode: occurrence.modeName,
                    elapsedMs: ms
                )
            }
            switch occurrence {
            case .index(let idx):
                guard idx >= 0 && idx < matches.count else {
                    let ms = elapsedMs(since: started)
                    return AgentCaptureResponse(
                        ok: false,
                        error: "occurrence_out_of_range",
                        window: window.meta,
                        query: around,
                        matchCount: matches.count,
                        occurrenceMode: occurrence.modeName,
                        otherMatches: matches,
                        elapsedMs: ms
                    )
                }
                selectedOccurrence = idx
                otherMatches = matches.filter { $0.index != idx }
                let crop = AgentVisionGeometry.computeCropRect(
                    around: matches[idx].rect,
                    in: windowSize,
                    padX: padX,
                    padY: padY,
                    box: box
                )
                targets.append((idx, crop, baseOutputPath))
            case .union:
                var union = matches[0].rect.cgRect
                for m in matches.dropFirst() {
                    union = union.union(m.rect.cgRect)
                }
                let crop = AgentVisionGeometry.computeCropRect(
                    around: Rect(union),
                    in: windowSize,
                    padX: padX,
                    padY: padY,
                    box: box
                )
                targets.append((nil, crop, baseOutputPath))
            case .all:
                for m in matches {
                    let crop = AgentVisionGeometry.computeCropRect(
                        around: m.rect,
                        in: windowSize,
                        padX: padX,
                        padY: padY,
                        box: box
                    )
                    let indexedPath = matches.count == 1
                        ? baseOutputPath
                        : AgentVisionGeometry.indexedOutputPath(basePath: baseOutputPath, index: m.index)
                    targets.append((m.index, crop, indexedPath))
                }
            }
        } else if let rect {
            let crop = AgentVisionGeometry.clampRect(rect, in: windowSize)
            targets.append((nil, crop, baseOutputPath))
        } else {
            let full = Rect(x: 0, y: 0, width: window.frame.width, height: window.frame.height)
            targets.append((nil, full, baseOutputPath))
        }

        var outputs: [AgentCaptureOutput] = []
        for entry in targets {
            guard let cropped = AgentVisionGeometry.cropImage(windowImage, windowSize: windowSize, relativeRect: entry.cropRect),
                  AgentVisionGeometry.writePNG(cropped, to: entry.path)
            else {
                let ms = elapsedMs(since: started)
                provider.recordEvent(action: "capture", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: false, error: "write_failed")
                return AgentCaptureResponse(
                    ok: false,
                    error: "write_failed",
                    window: window.meta,
                    query: around,
                    matchCount: matchCount,
                    selectedOccurrence: selectedOccurrence,
                    occurrenceMode: occurrenceMode,
                    otherMatches: otherMatches,
                    elapsedMs: ms
                )
            }
            outputs.append(AgentCaptureOutput(
                occurrence: entry.occurrence,
                path: (entry.path as NSString).expandingTildeInPath,
                cropRect: entry.cropRect,
                imageWidth: cropped.width,
                imageHeight: cropped.height
            ))
        }

        let first = outputs.first
        let ms = elapsedMs(since: started)
        provider.recordEvent(action: "capture", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: true, error: nil)
        return AgentCaptureResponse(
            ok: true,
            window: window.meta,
            query: around,
            matchCount: matchCount,
            selectedOccurrence: selectedOccurrence,
            occurrenceMode: occurrenceMode,
            outputPath: first?.path,
            cropRect: first?.cropRect,
            imageWidth: first?.imageWidth,
            imageHeight: first?.imageHeight,
            outputs: outputs,
            otherMatches: otherMatches,
            elapsedMs: ms
        )
    }

    // MARK: - Wait (réactif hors @MainActor)

    public func wait(
        query: String,
        windowID: WindowID?,
        source: AgentSourceMode = .all,
        timeoutSeconds: Double = 10,
        intervalSeconds: Double = 0.25,
        absent: Bool = false
    ) -> AgentWaitResponse {
        let started = CFAbsoluteTimeGetCurrent()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return AgentWaitResponse(ok: false, matched: false, timedOut: false, absent: absent, error: "empty_query", query: query, elapsedMs: elapsedMs(since: started))
        }
        let clampedTimeout = min(120.0, max(0.05, timeoutSeconds))
        let clampedInterval = min(2.0, max(0.02, intervalSeconds))
        let deadline = Date().addingTimeInterval(clampedTimeout)
        var attempts = 0
        var lastWindow: AgentWindowMeta?

        while true {
            attempts += 1
            guard let window = resolveAndAuthorize(windowID: windowID, action: "wait", started: started) else {
                let reason = refusalOrNotFound(windowID: windowID)
                // Refus de sécurité ou module désactivé : arrêt immédiat sans boucler.
                if reason == "blocked_sensitive_app" || reason == "agent_disabled" {
                    return AgentWaitResponse(
                        ok: false,
                        matched: false,
                        timedOut: false,
                        absent: absent,
                        error: reason,
                        query: trimmed,
                        attempts: attempts,
                        elapsedMs: elapsedMs(since: started)
                    )
                }
                if Date() >= deadline {
                    return AgentWaitResponse(
                        ok: false,
                        matched: false,
                        timedOut: true,
                        absent: absent,
                        error: reason,
                        query: trimmed,
                        attempts: attempts,
                        elapsedMs: elapsedMs(since: started)
                    )
                }
                Thread.sleep(forTimeInterval: min(clampedInterval, max(0.01, deadline.timeIntervalSinceNow)))
                continue
            }
            lastWindow = window.meta
            let matches = collectMatches(query: trimmed, in: window, source: source, limit: 25)
            let satisfied = absent ? matches.isEmpty : !matches.isEmpty
            if satisfied {
                let ms = elapsedMs(since: started)
                provider.recordEvent(action: "wait", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: true, error: nil)
                return AgentWaitResponse(
                    ok: true,
                    matched: true,
                    timedOut: false,
                    absent: absent,
                    query: trimmed,
                    window: window.meta,
                    attempts: attempts,
                    matchCount: matches.count,
                    matches: matches,
                    elapsedMs: ms
                )
            }
            if Date() >= deadline {
                let ms = elapsedMs(since: started)
                provider.recordEvent(action: "wait", windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: ms, ok: false, error: "timeout")
                return AgentWaitResponse(
                    ok: false,
                    matched: false,
                    timedOut: true,
                    absent: absent,
                    error: "timeout",
                    query: trimmed,
                    window: lastWindow,
                    attempts: attempts,
                    matchCount: matches.count,
                    matches: matches,
                    elapsedMs: ms
                )
            }
            Thread.sleep(forTimeInterval: min(clampedInterval, max(0.01, deadline.timeIntervalSinceNow)))
        }
    }

    // MARK: - Helpers internes

    private func resolveAndAuthorize(windowID: WindowID?, action: String, started: CFAbsoluteTime) -> AgentResolvedWindow? {
        let config = provider.agentConfig()
        guard config.enabled else {
            provider.recordEvent(action: action, windowID: windowID?.rawValue, visibility: nil, elapsedMs: elapsedMs(since: started), ok: false, error: "agent_disabled")
            return nil
        }
        guard let window = provider.resolveWindow(windowID: windowID) else {
            provider.recordEvent(action: action, windowID: windowID?.rawValue, visibility: nil, elapsedMs: elapsedMs(since: started), ok: false, error: "window_not_found")
            return nil
        }
        if let refused = AgentSecurityGuard.refusalReason(config: config, bundleID: window.bundleID, appName: window.appName) {
            provider.recordEvent(action: action, windowID: window.windowID.rawValue, visibility: window.visibility.rawValue, elapsedMs: elapsedMs(since: started), ok: false, error: refused)
            return nil
        }
        return window
    }

    private func refusalOrNotFound(windowID: WindowID?) -> String {
        let config = provider.agentConfig()
        guard config.enabled else { return "agent_disabled" }
        guard let window = provider.resolveWindow(windowID: windowID) else { return "window_not_found" }
        if let refused = AgentSecurityGuard.refusalReason(config: config, bundleID: window.bundleID, appName: window.appName) {
            return refused
        }
        return "window_not_found"
    }

    private func collectItems(
        in window: AgentResolvedWindow,
        source: AgentSourceMode,
        preloadedImage: CGImage? = nil
    ) -> [AgentScannedItem] {
        var result: [AgentScannedItem] = []
        if source == .ax || source == .all {
            result.append(contentsOf: provider.scanAX(window: window))
        }
        if source == .ocr || source == .all {
            if let image = preloadedImage ?? provider.captureImage(window: window) {
                let ocrItems = provider.recognizeOCR(image: image, window: window)
                if source == .ocr {
                    result.append(contentsOf: ocrItems)
                } else {
                    // En mode `all`, on ajoute les lignes OCR qui ne dupliquent pas exactement une cible AX.
                    let existingFrames = result.map(\.rect)
                    for item in ocrItems {
                        if !ScreenSearchOCRService.overlapsExisting(item.rect, existingFrames: existingFrames) {
                            result.append(item)
                        }
                    }
                }
            }
        }
        return sortScannedItems(result)
    }

    private func collectMatches(
        query: String,
        in window: AgentResolvedWindow,
        source: AgentSourceMode,
        limit: Int,
        preloadedImage: CGImage? = nil
    ) -> [AgentMatch] {
        let needle = TargetSearchModel.compact(query)
        guard !needle.isEmpty else { return [] }

        var rawMatches: [(source: String, role: String, text: String, lineText: String, rect: Rect)] = []

        if source == .ax || source == .all {
            for item in provider.scanAX(window: window) {
                let matchedWords = matchingWordBoxes(in: item.words, needle: needle)
                if !matchedWords.isEmpty {
                    for w in matchedWords {
                        rawMatches.append((item.source, item.role, w.text, item.text, w.rect))
                    }
                } else if TargetSearchModel.compact(item.text).contains(needle) {
                    rawMatches.append((item.source, item.role, query, item.text, item.rect))
                }
            }
        }

        if source == .ocr || source == .all {
            if let image = preloadedImage ?? provider.captureImage(window: window) {
                let ocrItems = provider.recognizeOCR(image: image, window: window)
                for item in ocrItems {
                    let matchedWords = matchingWordBoxes(in: item.words, needle: needle)
                    if !matchedWords.isEmpty {
                        for w in matchedWords {
                            rawMatches.append((item.source, "OCRWord", w.text, item.text, w.rect))
                        }
                    } else if TargetSearchModel.compact(item.text).contains(needle) {
                        rawMatches.append((item.source, item.role, query, item.text, item.rect))
                    }
                }
            }
        }

        // Déduplication spatiale : si AX et OCR trouvent exactement le même mot au même endroit,
        // conserver AX (plus structuré) ou le premier candidat.
        var deduped: [(source: String, role: String, text: String, lineText: String, rect: Rect)] = []
        for candidate in rawMatches {
            let duplicate = deduped.contains { existing in
                rectOverlapRatio(candidate.rect, existing.rect) >= 0.55
            }
            if !duplicate {
                deduped.append(candidate)
            }
        }

        // Tri stable haut -> bas (bandes de 8 pt), puis gauche -> droite.
        deduped.sort { lhs, rhs in
            let rowL = Int((lhs.rect.y / 8.0).rounded(.down))
            let rowR = Int((rhs.rect.y / 8.0).rounded(.down))
            if rowL != rowR { return rowL < rowR }
            if abs(lhs.rect.x - rhs.rect.x) > 1 { return lhs.rect.x < rhs.rect.x }
            return lhs.rect.y < rhs.rect.y
        }

        return Array(deduped.prefix(limit)).enumerated().map { idx, m in
            let screenRect = Rect(
                x: window.frame.x + m.rect.x,
                y: window.frame.y + m.rect.y,
                width: m.rect.width,
                height: m.rect.height
            )
            return AgentMatch(
                index: idx,
                ref: "\(m.source):\(idx)",
                source: m.source,
                role: m.role,
                text: m.text,
                lineText: m.lineText,
                rect: m.rect,
                screenRect: screenRect
            )
        }
    }

    /// Trouve TOUTES les occurrences exactes ou multi-mots dans une ligne (utile si « écart » apparaît 2 fois sur la même ligne).
    private func matchingWordBoxes(in words: [AgentOCRWord], needle: String) -> [(text: String, rect: Rect)] {
        guard !words.isEmpty else { return [] }
        var found: [(text: String, rect: Rect)] = []
        var usedIndices = Set<Int>()
        for (idx, word) in words.enumerated() {
            if word.normalized.contains(needle) {
                found.append((word.text, word.rect))
                usedIndices.insert(idx)
            }
        }
        if !found.isEmpty { return found }
        // Requête multi-mots contigus (jusqu'à 8 mots).
        var start = 0
        while start < words.count {
            var combined = ""
            var joinedText: [String] = []
            var union = words[start].rect.cgRect
            var matchedEnd: Int?
            for end in start..<min(words.count, start + 8) {
                combined += words[end].normalized
                joinedText.append(words[end].text)
                union = union.union(words[end].rect.cgRect)
                if combined.contains(needle) {
                    matchedEnd = end
                    break
                }
            }
            if let end = matchedEnd {
                found.append((joinedText.joined(separator: " "), Rect(union)))
                start = end + 1
            } else {
                start += 1
            }
        }
        return found
    }

    private func sortScannedItems(_ items: [AgentScannedItem]) -> [AgentScannedItem] {
        items.sorted { lhs, rhs in
            let rowL = Int((lhs.rect.y / 8.0).rounded(.down))
            let rowR = Int((rhs.rect.y / 8.0).rounded(.down))
            if rowL != rowR { return rowL < rowR }
            return lhs.rect.x < rhs.rect.x
        }
    }

    private func rectOverlapRatio(_ a: Rect, _ b: Rect) -> Double {
        let ra = a.cgRect
        let rb = b.cgRect
        let inter = ra.intersection(rb)
        guard !inter.isNull, !inter.isEmpty else { return 0 }
        let minArea = min(ra.width * ra.height, rb.width * rb.height)
        guard minArea > 0 else { return 0 }
        return Double((inter.width * inter.height) / minArea)
    }

    private func deduplicatedLines(from texts: [String]) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        for raw in texts {
            for line in raw.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                if seen.insert(trimmed).inserted {
                    result.append(trimmed)
                }
            }
        }
        return result
    }

    private func defaultTempCapturePath(windowID: UInt32) -> String {
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        return "/tmp/roadie-agent-w\(windowID)-\(ts).png"
    }

    private func elapsedMs(since started: CFAbsoluteTime) -> Int {
        max(0, Int(((CFAbsoluteTimeGetCurrent() - started) * 1000).rounded()))
    }
}

// MARK: - Fournisseur macOS réel (AX monocible sans isCovered + SCK/Vision)

public struct LiveAgentVisionProvider: AgentVisionProviding {
    private let service: SnapshotService

    private static let chromiumBundles: Set<String> = [
        "com.google.chrome",
        "com.google.chrome.canary",
        "com.brave.browser",
        "com.microsoft.edgemac",
        "org.chromium.chromium",
        "com.vivaldi.vivaldi",
        "company.thebrowser.browser",
    ]

    public init(service: SnapshotService = SnapshotService()) {
        self.service = service
    }

    public func agentConfig() -> AgentConfig {
        service.effectiveConfig.agent
    }

    public func resolveWindow(windowID: WindowID?) -> AgentResolvedWindow? {
        let snapshot = service.snapshot(followFocus: false)
        let entry: ScopedWindowSnapshot?
        if let windowID {
            entry = snapshot.windows.first { $0.window.id == windowID }
        } else if let focused = service.focusedWindowID() ?? snapshot.focusedWindowID {
            entry = snapshot.windows.first { $0.window.id == focused }
        } else {
            entry = snapshot.windows.first
        }
        guard let entry else { return nil }
        let win = entry.window
        let bundleID = Self.resolvedBundleID(pid: win.pid, fallback: win.bundleID)
        let visibility = Self.visibility(for: entry, in: snapshot)
        let warning: String?
        if visibility != .active && Self.isChromiumOrElectron(pid: win.pid, bundleID: bundleID) {
            warning = "inactive_chromium_surface_may_be_stale"
        } else {
            warning = nil
        }
        return AgentResolvedWindow(
            windowID: win.id,
            pid: win.pid,
            appName: win.appName,
            bundleID: bundleID,
            title: win.title,
            frame: win.frame,
            visibility: visibility,
            freshnessWarning: warning
        )
    }

    public func scanAX(window: AgentResolvedWindow) -> [AgentScannedItem] {
        guard AXIsProcessTrusted() else { return [] }
        guard let axWindow = Self.axWindowElement(windowID: window.windowID.rawValue, pid: window.pid) else {
            return []
        }
        let appElement = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(appElement, 0.35)
        AXUIElementSetMessagingTimeout(axWindow, 0.35)
        if Self.isChromiumOrElectron(pid: window.pid, bundleID: window.bundleID) {
            _ = AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }

        let readableRoles: Set<String> = [
            "AXStaticText", "AXTextField", "AXTextArea", "AXSearchField", "AXComboBox",
            "AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton",
            "AXMenuItem", "AXTab", "AXHeading", "AXCell", "AXRow", "AXOutlineRow",
            "AXDisclosureTriangle",
        ]

        var stack: [(element: AXUIElement, depth: Int)] = [(axWindow, 0)]
        var visited = 0
        let maxNodes = 1500
        let maxDepth = 24
        let deadline = Date().addingTimeInterval(0.45)
        var seen = Set<UInt>()
        var items: [AgentScannedItem] = []

        while let (element, depth) = stack.popLast() {
            let hash = CFHash(element)
            guard seen.insert(hash).inserted else { continue }
            visited += 1
            if visited > maxNodes || Date() > deadline { break }

            let role = Self.copyString(element, kAXRoleAttribute)
            let subrole = Self.copyString(element, kAXSubroleAttribute)

            // Sécurité stricte : ne jamais lire un champ mot de passe ni ses enfants.
            if AgentSecurityGuard.isSecureAXNode(role: role, subrole: subrole) {
                continue
            }

            if let role, readableRoles.contains(role), let absFrame = Self.copyFrame(element) {
                if let clipped = AppTargetQueryService.visibleFrame(absFrame, in: window.frame) {
                    let relRect = Rect(
                        x: (clipped.x - window.frame.x).rounded(),
                        y: (clipped.y - window.frame.y).rounded(),
                        width: clipped.width.rounded(),
                        height: clipped.height.rounded()
                    )
                    let text = Self.extractReadableText(element: element, role: role)
                    if !text.isEmpty {
                        // Pour un grand champ texte (TextEdit, éditeur…), tenter d'extraire les lignes.
                        if role == "AXTextArea" && text.contains("\n") {
                            let lineItems = Self.splitTextAreaLines(
                                text: text,
                                element: element,
                                windowFrame: window.frame,
                                fallbackRect: relRect
                            )
                            items.append(contentsOf: lineItems)
                        } else {
                            items.append(AgentScannedItem(source: "ax", role: role, text: text, rect: relRect))
                        }
                    }
                }
            }

            if depth < maxDepth {
                let children = Self.copyChildren(element)
                for child in children.reversed() {
                    stack.append((child, depth + 1))
                }
            }
        }
        return items
    }

    public func captureImage(window: AgentResolvedWindow) -> CGImage? {
        ScreenSearchOCRService.captureWindowImage(
            windowID: window.windowID.rawValue,
            preloadedWindow: nil,
            onScreenWindowsOnly: false
        )
    }

    public func recognizeOCR(image: CGImage, window: AgentResolvedWindow) -> [AgentScannedItem] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["fr-FR", "en-US"]
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        let observations = request.results ?? []
        let localWindowRect = Rect(x: 0, y: 0, width: window.frame.width, height: window.frame.height)
        var items: [AgentScannedItem] = []
        items.reserveCapacity(observations.count)
        for obs in observations {
            guard let candidate = obs.topCandidates(1).first else { continue }
            let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let lineRect = ScreenSearchOCRService.normalizedBoxToAXRect(obs.boundingBox, in: localWindowRect)
            guard lineRect.width >= 4, lineRect.height >= 4 else { continue }
            var words: [AgentOCRWord] = []
            text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .byWords) { sub, range, _, _ in
                guard let sub else { return }
                let compact = TargetSearchModel.compact(sub)
                guard !compact.isEmpty else { return }
                guard let box = try? candidate.boundingBox(for: range) else { return }
                let wordRect = ScreenSearchOCRService.normalizedBoxToAXRect(box.boundingBox, in: localWindowRect)
                guard wordRect.width >= 3, wordRect.height >= 3 else { return }
                words.append(AgentOCRWord(text: sub, normalized: compact, rect: wordRect))
            }
            items.append(AgentScannedItem(
                source: "ocr",
                role: "OCRLine",
                text: text,
                rect: lineRect,
                words: words
            ))
        }
        return items
    }

    public func recordEvent(action: String, windowID: UInt32?, visibility: String?, elapsedMs: Int, ok: Bool, error: String?) {
        // Zéro texte capturé ni secret dans events.jsonl : uniquement les métadonnées techniques.
        var payload: [String: String] = [
            "action": action,
            "ok": String(ok),
            "elapsedMs": String(elapsedMs),
        ]
        if let windowID { payload["windowId"] = String(windowID) }
        if let visibility { payload["visibility"] = visibility }
        if let error { payload["error"] = error }
        service.effectiveEvents.append(RoadieEvent(
            type: "agent.query",
            scope: nil,
            details: payload
        ))
    }

    // MARK: - Helpers AX & métadonnées

    private static func visibility(for entry: ScopedWindowSnapshot, in snapshot: DaemonSnapshot) -> AgentWindowVisibility {
        if !entry.window.isOnScreen { return .offscreen }
        let virtualMaxX = snapshot.displays.map { $0.frame.x + $0.frame.width }.max() ?? 0
        if virtualMaxX > 0 && entry.window.frame.x >= virtualMaxX - 4 {
            return .inactiveStage
        }
        if let scope = entry.scope {
            let activeStage = snapshot.state.displays[scope.displayID]?.desktops[scope.desktopID]?.activeStageID
            if let activeStage, activeStage != scope.stageID {
                return .inactiveStage
            }
        }
        return .active
    }

    private static func resolvedBundleID(pid: pid_t, fallback: String) -> String {
        if !fallback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return fallback
        }
        if let running = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier, !running.isEmpty {
            return running
        }
        var buffer = [UInt8](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "" }
        let execPath = String(decoding: buffer.prefix(Int(length)), as: UTF8.self)
        guard let appRange = execPath.range(of: ".app/") else { return "" }
        let bundleURL = URL(fileURLWithPath: String(execPath[..<appRange.lowerBound]) + ".app")
        return Bundle(url: bundleURL)?.bundleIdentifier ?? ""
    }

    private static func isChromiumOrElectron(pid: pid_t, bundleID: String) -> Bool {
        if chromiumBundles.contains(bundleID.lowercased()) { return true }
        if let url = NSRunningApplication(processIdentifier: pid)?.bundleURL {
            return AppTargetQueryService.isElectronBundle(at: url)
        }
        return false
    }

    private static func axWindowElement(windowID: CGWindowID, pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.35)
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &raw) == .success,
              let windows = raw as? [AXUIElement]
        else { return nil }
        for candidate in windows {
            if let candidateID = axWindowID(candidate), candidateID == windowID {
                return candidate
            }
        }
        return nil
    }

    private static func axWindowID(_ element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard _AXUIElementGetWindow(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    private static func copyString(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func copyFrame(_ element: AXUIElement) -> Rect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef,
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID()
        else { return nil }
        let posVal = unsafeDowncast(posRef, to: AXValue.self)
        let sizeVal = unsafeDowncast(sizeRef, to: AXValue.self)
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posVal, .cgPoint, &point),
              AXValueGetValue(sizeVal, .cgSize, &size),
              size.width > 0, size.height > 0
        else { return nil }
        return Rect(x: Double(point.x), y: Double(point.y), width: Double(size.width), height: Double(size.height))
    }

    private static func copyChildren(_ element: AXUIElement) -> [AXUIElement] {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &raw) == .success,
              let list = raw as? [AXUIElement]
        else { return [] }
        return list
    }

    private static func extractReadableText(element: AXUIElement, role: String) -> String {
        let title = copyString(element, kAXTitleAttribute)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let desc = copyString(element, kAXDescriptionAttribute)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let value = copyString(element, kAXValueAttribute)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if role == "AXTextArea" || role == "AXStaticText" || role == "AXTextField" || role == "AXSearchField" {
            if !value.isEmpty { return value }
            if !title.isEmpty { return title }
            return desc
        }
        if !title.isEmpty && !value.isEmpty && title != value {
            return "\(title): \(value)"
        }
        if !title.isEmpty { return title }
        if !desc.isEmpty { return desc }
        return value
    }

    /// Découpe une `AXTextArea` multi-lignes en items par ligne avec boîte précise si
    /// `AXBoundsForRangeParameterizedAttribute` est supporté par l'application (TextEdit, Notes…).
    private static func splitTextAreaLines(
        text: String,
        element: AXUIElement,
        windowFrame: Rect,
        fallbackRect: Rect
    ) -> [AgentScannedItem] {
        let nsText = text as NSString
        var items: [AgentScannedItem] = []
        var location = 0
        var lineCount = 0
        let maxLines = 120
        while location < nsText.length && lineCount < maxLines {
            let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
            let rawLine = nsText.substring(with: lineRange)
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let rect = copyBoundsForRange(element, range: lineRange, windowFrame: windowFrame) ?? fallbackRect
                items.append(AgentScannedItem(source: "ax", role: "AXTextLine", text: trimmed, rect: rect))
                lineCount += 1
            }
            location = NSMaxRange(lineRange)
            if lineRange.length == 0 { break }
        }
        return items
    }

    private static func copyBoundsForRange(_ element: AXUIElement, range: NSRange, windowFrame: Rect) -> Rect? {
        var cfRange = CFRange(location: range.location, length: range.length)
        guard let rangeValue = AXValueCreate(.cfRange, &cfRange) else { return nil }
        var outRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rangeValue,
            &outRef
        ) == .success,
              let outRef,
              CFGetTypeID(outRef) == AXValueGetTypeID()
        else { return nil }
        let rectVal = unsafeDowncast(outRef, to: AXValue.self)
        var cgRect = CGRect.zero
        guard AXValueGetValue(rectVal, .cgRect, &cgRect), cgRect.width > 0, cgRect.height > 0 else { return nil }
        let absRect = Rect(cgRect)
        guard let clipped = AppTargetQueryService.visibleFrame(absRect, in: windowFrame) else { return nil }
        return Rect(
            x: (clipped.x - windowFrame.x).rounded(),
            y: (clipped.y - windowFrame.y).rounded(),
            width: clipped.width.rounded(),
            height: clipped.height.rounded()
        )
    }
}

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

// MARK: - Exécuteur CLI hors `@MainActor` pour `roadie agent …`

public enum AgentCommandRunner {
    /// Exécute `roadie agent <find|read|capture|wait> ...` hors `@MainActor` (sur file dédiée du socket
    /// ou en local dans les tests) sans jamais bloquer la boucle WM 120 Hz.
    public static func run(
        args: [String],
        vision: AgentVisionService
    ) -> CLIResponse {
        guard let verb = args.first else {
            return CLIResponse(exitCode: 64, stderr: usageText())
        }
        let tail = Array(args.dropFirst())
        switch verb {
        case "find":
            return runFind(tail, vision: vision)
        case "read":
            return runRead(tail, vision: vision)
        case "capture":
            return runCapture(tail, vision: vision)
        case "wait":
            return runWait(tail, vision: vision)
        case "--help", "-h", "help":
            return CLIResponse(exitCode: 0, stdout: usageText())
        default:
            return CLIResponse(exitCode: 64, stderr: "roadie agent: unknown subcommand \(verb)\n" + usageText())
        }
    }

    public static func run(args: [String], service: SnapshotService) -> CLIResponse {
        run(args: args, vision: AgentVisionService(service: service))
    }

    // MARK: - Sous-commandes

    private static func runFind(_ args: [String], vision: AgentVisionService) -> CLIResponse {
        let json = args.contains("--json")
        let windowID: WindowID?
        do {
            windowID = try parseOptionalWindowID(in: args)
        } catch {
            return CLIResponse(exitCode: 64, stderr: "roadie agent find: \(error)\n")
        }
        let source = parseSource(in: args) ?? .all
        let limit = parseInt(after: "--limit", in: args) ?? 50
        let query = value(after: "--text", in: args)
            ?? value(after: "--query", in: args)
            ?? firstPositional(in: args, valueFlags: ["--window", "--source", "--limit", "--text", "--query"])
        guard let query, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return CLIResponse(exitCode: 64, stderr: "roadie agent find requires a query text\n")
        }
        let response = vision.find(query: query, windowID: windowID, source: source, limit: limit)
        if json {
            return jsonResponse(response, exitCode: response.ok ? 0 : 1)
        }
        guard response.ok else {
            return CLIResponse(exitCode: 1, stderr: "roadie agent find: \(response.error ?? "failed")\n")
        }
        var lines: [String] = []
        if let win = response.window {
            lines.append("window=\(win.windowId) app=\(win.appName) visibility=\(win.visibility.rawValue) matches=\(response.matchCount) elapsed=\(response.elapsedMs)ms")
            if let warn = win.freshnessWarning {
                lines.append("warning: \(warn)")
            }
        }
        for m in response.matches {
            lines.append("[\(m.index)] \(m.ref) (\(m.role)) rect=\(Int(m.rect.x)),\(Int(m.rect.y)),\(Int(m.rect.width)),\(Int(m.rect.height)) text=\(m.lineText)")
        }
        return CLIResponse(exitCode: 0, stdout: lines.joined(separator: "\n") + "\n")
    }

    private static func runRead(_ args: [String], vision: AgentVisionService) -> CLIResponse {
        let json = args.contains("--json")
        let windowID: WindowID?
        do {
            windowID = try parseOptionalWindowID(in: args)
        } catch {
            return CLIResponse(exitCode: 64, stderr: "roadie agent read: \(error)\n")
        }
        let source = parseSource(in: args) ?? .all
        let limit = parseInt(after: "--limit", in: args) ?? 200
        let rect: Rect?
        if let rawRect = value(after: "--rect", in: args) {
            guard let parsed = AgentVisionGeometry.parseRect(rawRect) else {
                return CLIResponse(exitCode: 64, stderr: "roadie agent read: invalid --rect (expected X,Y,W,H)\n")
            }
            rect = parsed
        } else {
            rect = nil
        }
        let around = value(after: "--around", in: args)
        let occurrence = parseInt(after: "--occurrence", in: args) ?? 0
        let pad = parseDouble(after: "--pad", in: args) ?? 160
        let padX = parseDouble(after: "--pad-x", in: args) ?? pad
        let padY = parseDouble(after: "--pad-y", in: args) ?? pad
        let box: CGSize?
        if let rawBox = value(after: "--box", in: args) {
            guard let parsed = AgentVisionGeometry.parseSize(rawBox) else {
                return CLIResponse(exitCode: 64, stderr: "roadie agent read: invalid --box (expected WxH)\n")
            }
            box = parsed
        } else {
            box = nil
        }

        let response = vision.read(
            windowID: windowID,
            source: source,
            rect: rect,
            around: around,
            occurrence: occurrence,
            padX: padX,
            padY: padY,
            box: box,
            limit: limit
        )
        if json {
            return jsonResponse(response, exitCode: response.ok ? 0 : 1)
        }
        guard response.ok else {
            return CLIResponse(exitCode: 1, stderr: "roadie agent read: \(response.error ?? "failed")\n")
        }
        return CLIResponse(exitCode: 0, stdout: response.text.isEmpty ? "" : response.text + "\n")
    }

    private static func runCapture(_ args: [String], vision: AgentVisionService) -> CLIResponse {
        let json = args.contains("--json")
        let windowID: WindowID?
        do {
            windowID = try parseOptionalWindowID(in: args)
        } catch {
            return CLIResponse(exitCode: 64, stderr: "roadie agent capture: \(error)\n")
        }
        let source = parseSource(in: args) ?? .all
        let outPath = value(after: "--out", in: args)
        let rect: Rect?
        if let rawRect = value(after: "--rect", in: args) {
            guard let parsed = AgentVisionGeometry.parseRect(rawRect) else {
                return CLIResponse(exitCode: 64, stderr: "roadie agent capture: invalid --rect (expected X,Y,W,H)\n")
            }
            rect = parsed
        } else {
            rect = nil
        }
        let around = value(after: "--around", in: args)
        let occurrence: AgentOccurrenceSelection
        if let rawOcc = value(after: "--occurrence", in: args) {
            guard let parsed = AgentOccurrenceSelection.parse(rawOcc) else {
                return CLIResponse(exitCode: 64, stderr: "roadie agent capture: invalid --occurrence (expected N, union, or all)\n")
            }
            occurrence = parsed
        } else {
            occurrence = .index(0)
        }
        let pad = parseDouble(after: "--pad", in: args) ?? 160
        let padX = parseDouble(after: "--pad-x", in: args) ?? pad
        let padY = parseDouble(after: "--pad-y", in: args) ?? pad
        let box: CGSize?
        if let rawBox = value(after: "--box", in: args) {
            guard let parsed = AgentVisionGeometry.parseSize(rawBox) else {
                return CLIResponse(exitCode: 64, stderr: "roadie agent capture: invalid --box (expected WxH)\n")
            }
            box = parsed
        } else {
            box = nil
        }

        let response = vision.capture(
            windowID: windowID,
            outPath: outPath,
            rect: rect,
            around: around,
            occurrence: occurrence,
            padX: padX,
            padY: padY,
            box: box,
            source: source
        )
        if json {
            return jsonResponse(response, exitCode: response.ok ? 0 : 1)
        }
        guard response.ok else {
            return CLIResponse(exitCode: 1, stderr: "roadie agent capture: \(response.error ?? "failed")\n")
        }
        var lines = response.outputs.map { "\($0.path) (\($0.imageWidth)x\($0.imageHeight))" }
        if !response.otherMatches.isEmpty {
            lines.append("other_matches=\(response.otherMatches.count) (pass --occurrence N|union|all)")
        }
        return CLIResponse(exitCode: 0, stdout: lines.joined(separator: "\n") + "\n")
    }

    private static func runWait(_ args: [String], vision: AgentVisionService) -> CLIResponse {
        let json = args.contains("--json")
        let absent = args.contains("--absent")
        let windowID: WindowID?
        do {
            windowID = try parseOptionalWindowID(in: args)
        } catch {
            return CLIResponse(exitCode: 64, stderr: "roadie agent wait: \(error)\n")
        }
        let source = parseSource(in: args) ?? .all
        let timeout = parseDouble(after: "--timeout", in: args) ?? 10
        let interval = parseDouble(after: "--interval", in: args) ?? 0.25
        let query = value(after: "--text", in: args)
            ?? value(after: "--query", in: args)
            ?? firstPositional(in: args, valueFlags: ["--window", "--source", "--timeout", "--interval", "--text", "--query"])
        guard let query, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return CLIResponse(exitCode: 64, stderr: "roadie agent wait requires --text QUERY\n")
        }
        let response = vision.wait(
            query: query,
            windowID: windowID,
            source: source,
            timeoutSeconds: timeout,
            intervalSeconds: interval,
            absent: absent
        )
        if json {
            return jsonResponse(response, exitCode: response.matched ? 0 : 1)
        }
        guard response.matched else {
            return CLIResponse(exitCode: 1, stderr: "roadie agent wait: \(response.error ?? "timeout") after \(response.elapsedMs)ms\n")
        }
        return CLIResponse(
            exitCode: 0,
            stdout: "matched=\(response.matched) absent=\(response.absent) matches=\(response.matchCount) attempts=\(response.attempts) elapsed=\(response.elapsedMs)ms\n"
        )
    }

    // MARK: - Parsing utilitaire

    private struct ParseError: Error, CustomStringConvertible {
        let description: String
    }

    private static func parseOptionalWindowID(in args: [String]) throws -> WindowID? {
        guard let raw = value(after: "--window", in: args) else { return nil }
        guard let id = CLICommandRouter.windowID(raw) else {
            throw ParseError(description: "invalid --window id '\(raw)'")
        }
        return id
    }

    private static func parseSource(in args: [String]) -> AgentSourceMode? {
        guard let raw = value(after: "--source", in: args)?.lowercased() else { return nil }
        return AgentSourceMode(rawValue: raw)
    }

    private static func parseInt(after flag: String, in args: [String]) -> Int? {
        guard let raw = value(after: flag, in: args) else { return nil }
        return Int(raw)
    }

    private static func parseDouble(after flag: String, in args: [String]) -> Double? {
        guard let raw = value(after: flag, in: args) else { return nil }
        return Double(raw)
    }

    private static func value(after flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    private static func firstPositional(in args: [String], valueFlags: Set<String>) -> String? {
        var i = 0
        while i < args.count {
            let token = args[i]
            if valueFlags.contains(token) {
                i += 2
                continue
            }
            if token.hasPrefix("-") {
                i += 1
                continue
            }
            return token
        }
        return nil
    }

    private static func jsonResponse<T: Encodable>(_ value: T, exitCode: Int32) -> CLIResponse {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value),
              let text = String(data: data, encoding: .utf8)
        else {
            return CLIResponse(exitCode: 70, stderr: "roadie agent: failed to encode JSON\n")
        }
        return CLIResponse(exitCode: exitCode, stdout: text + "\n")
    }

    private static func usageText() -> String {
        """
        Usage:
          roadie agent find QUERY [--window ID] [--source ax|ocr|all] [--limit N] [--json]
          roadie agent read [--window ID] [--source ax|ocr|all] [--rect X,Y,W,H] [--around TEXT [--occurrence N] [--pad PX | --pad-x PX --pad-y PX | --box WxH]] [--limit N] [--json]
          roadie agent capture [--window ID] [--out PATH] [--rect X,Y,W,H] [--around TEXT [--occurrence N|union|all] [--pad PX | --pad-x PX --pad-y PX | --box WxH]] [--source ax|ocr|all] [--json]
          roadie agent wait --text QUERY [--window ID] [--source ax|ocr|all] [--timeout S] [--interval S] [--absent] [--json]
        """
    }
}
