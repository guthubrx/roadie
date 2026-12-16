import AppKit
import CoreGraphics
import Foundation
import RoadieAX
import RoadieCore

public struct RestoreSafetyWindow: Codable, Equatable, Sendable {
    public var windowID: UInt32
    public var pid: Int32? = nil
    public var appName: String
    public var bundleID: String
    public var title: String
    public var frame: Rect

    fileprivate func frame(for window: WindowSnapshot) -> Rect? {
        guard window.matchesOwner(bundleID: bundleID, pid: pid) else { return nil }
        // Les instantanés anciens ne permettent pas de vérifier le processus.
        if pid == nil {
            guard !appName.isEmpty, appName == window.appName,
                  !title.isEmpty, title == window.title else { return nil }
        }
        return frame
    }
}

private extension PersistentStageMember {
    // Les anciennes stages ont un titre de fenêtre, mais aucun nom d'application.
    func frame(for window: WindowSnapshot) -> Rect? {
        guard window.matchesOwner(bundleID: bundleID, pid: pid),
              pid != nil || (!title.isEmpty && title == window.title) else { return nil }
        return frame
    }
}

public struct RestoreSafetySnapshot: Codable, Equatable, Sendable {
    public var generatedAt: Date
    public var windows: [RestoreSafetyWindow]
}

public struct RestoreSafetyStatus: Codable, Equatable, Sendable {
    public var path: String
    public var exists: Bool
    public var generatedAt: Date?
    public var windowCount: Int
    public var sizeBytes: Int64
}

public struct RestoreSafetyApplyResult: Codable, Equatable, Sendable {
    public var path: String
    public var attempted: Int
    public var applied: Int
    /// Pour `unhideAll` : fenêtres connues restées cachées (échec AX, cadre ajusté mais encore
    /// caché ou hors écran, membre introuvable sans preuve de fermeture).
    public var failed: Int
    public var missing: Int
    public var identityMismatches: Int?
}

public struct RestoreSafetyRunMarker: Codable, Equatable, Sendable {
    public var pid: Int32
    public var startedAt: Date
    public var cleanExitAt: Date?
    /// Arrêt volontaire demandé, même si la restauration reste incomplète. Un marqueur
    /// ancien sans ce champ garde la détection de crash et la reprise habituelles.
    public var shutdownRequestedAt: Date?
    public var snapshotPath: String
    /// pid du processus qui restaure hors verrou pour ce marqueur (watcher). Tant qu'il vit,
    /// un nouveau démarrage ne relance pas la même restauration. Absent des anciens fichiers.
    public var recoveryOwnerPID: Int32?

    public var cleanExit: Bool { cleanExitAt != nil }
}

public struct RestoreSafetyService {
    private let path: String
    private let markerPath: String
    private let service: SnapshotService
    private let eventLog: EventLog
    private let windowsWithoutSpace: @Sendable (Set<WindowID>) -> Set<WindowID>?
    private let isApplicationHidden: @Sendable (Int32) -> Bool

    public init(
        path: String = "~/.local/state/roadies/restore.json",
        markerPath: String = "~/.local/state/roadies/restore-run.json",
        service: SnapshotService = SnapshotService(),
        eventLog: EventLog = EventLog(),
        windowsWithoutSpace: @escaping @Sendable (Set<WindowID>) -> Set<WindowID>? = SpaceProbe.windowsWithoutSpace,
        isApplicationHidden: @escaping @Sendable (Int32) -> Bool = { NSRunningApplication(processIdentifier: $0)?.isHidden == true }
    ) {
        self.path = NSString(string: path).expandingTildeInPath
        self.markerPath = NSString(string: markerPath).expandingTildeInPath
        self.service = service
        self.eventLog = eventLog
        self.windowsWithoutSpace = windowsWithoutSpace
        self.isApplicationHidden = isApplicationHidden
    }

    /// Écrit la dernière frame visible de chaque fenêtre gérée (FR-037). Une fenêtre masquée
    /// prend la frame de son membre de stage (ou celle du snapshot précédent) : le snapshot ne
    /// contient jamais de position masquée. Les entrées sont triées par `windowID` (Lot D) et
    /// aucune écriture disque n'a lieu si seules la pile Z (focus) ou les titres dynamiques ont changé.
    // O(n log n + m), n = fenêtres live, m = membres de stage.
    public func writeSnapshot(snapshot supplied: DaemonSnapshot? = nil) throws -> RestoreSafetySnapshot {
        let previous: RestoreSafetySnapshot?
        switch loadSnapshotResult() {
        case .loaded(let loaded): previous = loaded
        case .missing: previous = nil
        case .corrupt(let error): throw error // conservé en `.corrupt-<date>`, jamais écrasé (FR-015)
        }
        // SPEC-062 : pendant Mission Control, les fenêtres masquées paraissent visibles et réduites ;
        // les enregistrer comme « dernière frame visible » les rétrécirait à la restauration.
        if let previous, service.isMissionControlActive() { return previous }
        let snapshot = supplied ?? service.snapshot()
        let memberFrames = Self.visibleMemberFrames(service.effectiveStageStore.state(), displays: snapshot.displays)
        let previousFrames = Self.visibleFrames(of: previous, displays: snapshot.displays)
        let windows = snapshot.windows
            .filter { $0.window.isTileCandidate && $0.scope != nil }
            .compactMap { entry -> RestoreSafetyWindow? in
                var frame = entry.window.frame
                if HiddenWindowPlacement.isHidden(frame.cgRect, in: snapshot.displays) {
                    guard let visible = memberFrames[entry.window.id.rawValue]?.frame(for: entry.window)
                        ?? previousFrames[entry.window.id.rawValue]?.frame(for: entry.window) else {
                        return nil
                    }
                    frame = visible
                }
                return RestoreSafetyWindow(
                    windowID: entry.window.id.rawValue,
                    pid: entry.window.pid,
                    appName: entry.window.appName,
                    bundleID: entry.window.bundleID,
                    title: entry.window.title,
                    frame: frame
                )
            }
            .sorted { $0.windowID < $1.windowID }
        if let previous, Self.hasSameRestorableState(previous.windows, windows) {
            return previous
        }
        let restore = RestoreSafetySnapshot(generatedAt: Date(), windows: windows)
        let url = URL(fileURLWithPath: path)
        try JSONPersistence.writeThrowing(restore, to: url) { encoder in
            encoder.dateEncodingStrategy = .iso8601
        }
        eventLog.append(RoadieEventEnvelope(
            id: "restore_\(UUID().uuidString)",
            type: "restore.snapshot_written",
            scope: .restore,
            subject: AutomationSubject(kind: "snapshot", id: url.path),
            cause: .command,
            payload: [
                "path": .string(url.path),
                "window_count": .int(restore.windows.count)
            ]
        ))
        return restore
    }

    /// Sauvegarde périodique : partager l'acquisition des lecteurs sans retenir
    /// l'interface. Une annulation ne remplace jamais le dernier retour arrière.
    @MainActor public func writeSnapshotAsync() async throws -> RestoreSafetySnapshot? {
        guard !service.isMissionControlActive(),
              let snapshot = await service.readerSnapshot(), !Task.isCancelled,
              !service.isMissionControlActive() else { return nil }
        return try writeSnapshot(snapshot: snapshot)
    }

    /// Ramène chaque fenêtre masquée à sa dernière frame visible connue : union des membres de
    /// stage (prioritaires, plus récents) et du snapshot de restauration. Une fenêtre sans frame
    /// connue est centrée sur l'écran principal ; une frame dont l'écran a disparu est replacée
    /// sur l'écran principal. Utilisé à l'arrêt, après un crash et par `roadie restore unhide-all`.
    ///
    /// Fenêtres visées (FR-037) : celles détectées cachées par position, les fenêtres gérées
    /// dont le centre est hors de tout écran présent, plus les membres des
    /// stages non affichées (preuve de masquage qui ne dépend pas du bord, recalculé si l'écran
    /// le plus à droite disparaît). Un membre absent du snapshot (le provider ne liste que les
    /// fenêtres à l'écran) est cherché par l'écriture AX parmi toutes les fenêtres de son pid.
    /// Un membre introuvable dont le processus n'est pas prouvé mort compte comme échec.
    // O(n + m + f log f), n = fenêtres live, m = membres, f = échecs.
    public func unhideAll(skipManagedInactiveStages: Bool = false) -> RestoreSafetyApplyResult {
        // Génération ouverte à l'entrée de la commande (A13, T223).
        let generation = PlacementGeneration.shared.next()
        let current = service.snapshot(followFocus: false)
        let displays = current.displays
        let state = service.effectiveStageStore.state()
        let memberFrames = Self.visibleMemberFrames(state, displays: displays)
        let liveByID = Dictionary(current.windows.map { ($0.window.id.rawValue, $0.window) }, uniquingKeysWith: { first, _ in first })
        func stillOwnsWindow(_ member: PersistentStageMember) -> Bool {
            guard let live = liveByID[member.windowID.rawValue] else { return true }
            return member.frame(for: live) != nil
        }
        let managedInactiveIDs: Set<UInt32> = skipManagedInactiveStages
            ? Set(Self.hiddenStageMembers(state).filter(stillOwnsWindow).map { $0.windowID.rawValue })
            : []
        var saved: RestoreSafetySnapshot?
        if case .loaded(let loaded) = loadSnapshotResult() { saved = loaded }
        let savedFrames = Self.visibleFrames(of: saved, displays: displays)

        var targets: [WindowSnapshot] = []
        var targetIDs = Set<UInt32>()
        let nativeMemberIDs = Set(state.scopes.flatMap(\.stages).flatMap(\.members)
            .filter { $0.presentationState == .nativeFullscreen && stillOwnsWindow($0) }.map { $0.windowID.rawValue })
        var skippedNativeIDs = Set<UInt32>()
        func addTarget(_ window: WindowSnapshot) {
            guard !managedInactiveIDs.contains(window.id.rawValue) else { return }
            // L'état AX actuel prime sur l'ancien état du membre (sortie du plein écran).
            // macOS gère ces Spaces : les déplacer par AX ne restaure pas un parking Roadie.
            guard !(window.furniture?.isNativeFullscreen ?? nativeMemberIDs.contains(window.id.rawValue)) else {
                skippedNativeIDs.insert(window.id.rawValue)
                return
            }
            if targetIDs.insert(window.id.rawValue).inserted { targets.append(window) }
        }
        for entry in current.windows {
            let frame = entry.window.frame.cgRect
            let center = CGPoint(x: frame.midX, y: frame.midY)
            // Fenêtre gérée dont le centre est hors de tout écran présent : voisine de la stage
            // active masquée par un zoom quand l'écran le plus à droite disparaît (`isHidden`
            // ne reconnaît plus ce bord). O(d), d = nombre d'écrans.
            let offDisplays = entry.window.isTileCandidate && entry.scope != nil
                && !displays.contains { $0.frame.cgRect.contains(center) }
            if offDisplays || HiddenWindowPlacement.isHidden(frame, in: displays) {
                addTarget(entry.window)
            }
        }
        var unreachableIDs = Set<UInt32>()
        var staleIDs = Set<UInt32>()
        var offscreenMemberPIDs: [UInt32: Int32] = [:]
        if !skipManagedInactiveStages {
            for member in Self.hiddenStageMembers(state) where !targetIDs.contains(member.windowID.rawValue) {
                // L'inventaire de TOUS les Spaces fait foi pour une identité absente du
                // relevé AX. Un PID encore vivant ne prouve pas que son ancienne fenêtre
                // existe, ni qu'un identifiant réutilisé lui appartient encore.
                if liveByID[member.windowID.rawValue] == nil, let inventory = current.existingWindowPIDs,
                   inventory[member.windowID] == nil || member.pid.map({ inventory[member.windowID] != $0 }) == true {
                    staleIDs.insert(member.windowID.rawValue)
                    continue
                }
                if let live = liveByID[member.windowID.rawValue] {
                    guard member.frame(for: live) != nil else {
                        staleIDs.insert(member.windowID.rawValue)
                        continue
                    }
                    if !Self.isVisible(live.frame, displays: displays) { addTarget(live) }
                } else if nativeMemberIDs.contains(member.windowID.rawValue) {
                    skippedNativeIDs.insert(member.windowID.rawValue)
                } else if let pid = member.pid {
                    // pid mort : fenêtre fermée, rien à restaurer.
                    guard ProcessLiveness.isAlive(pid) else { continue }
                    if current.existingWindowPIDs?[member.windowID] == pid {
                        offscreenMemberPIDs[member.windowID.rawValue] = pid
                    }
                    addTarget(WindowSnapshot(
                        id: member.windowID,
                        pid: pid,
                        appName: "",
                        bundleID: member.bundleID,
                        title: member.title,
                        frame: member.frame,
                        isOnScreen: false,
                        isTileCandidate: true
                    ))
                } else if targetIDs.insert(member.windowID.rawValue).inserted {
                    // Sans pid connu (ancien fichier), ni adressable ni prouvée fermée.
                    unreachableIDs.insert(member.windowID.rawValue)
                }
            }
        }

        var unknown = 0
        let commands = targets.map { window -> ApplyCommand in
            let known = memberFrames[window.id.rawValue]?.frame(for: window)
                ?? savedFrames[window.id.rawValue]?.frame(for: window)
            if known == nil { unknown += 1 }
            var command = ApplyCommand(window: window, frame: Self.onScreen(known ?? window.frame, displays: displays))
            command.trigger = .restore
            return command
        }
        let result = service.apply(ApplyPlan(commands: commands), generation: generation)
        // Un cadre ajusté par l'application compte comme succès s'il est visible, sinon échec.
        let clampedHiddenItems = result.items.filter { item in
            item.status == .clamped && !(item.actual.map { Self.isVisible($0, displays: displays) } ?? false)
        }
        let clampedHidden = clampedHiddenItems.count
        var rawFailedIDs = Set(result.items.filter { $0.status == .failed }.map { $0.windowID.rawValue })
        // Fenêtre fermée mais gardée en mémoire par son application (ex. AlDente) : absente
        // du relevé AX, écriture AX impossible, application visible et aucun Space SkyLight.
        let retiredCandidates = Set(rawFailedIDs.compactMap { raw -> WindowID? in
            guard let pid = offscreenMemberPIDs[raw], !isApplicationHidden(pid) else { return nil }
            return WindowID(rawValue: raw)
        })
        if !retiredCandidates.isEmpty, let withoutSpace = windowsWithoutSpace(retiredCandidates), !withoutSpace.isEmpty {
            let retiredRaw = Set(withoutSpace.map(\.rawValue))
            rawFailedIDs.subtract(retiredRaw)
            staleIDs.formUnion(retiredRaw)
        }
        let failedIDs = rawFailedIDs
            .union(clampedHiddenItems.map { $0.windowID.rawValue }).union(unreachableIDs)
        let report = RestoreSafetyApplyResult(
            path: path,
            attempted: result.attempted + unreachableIDs.count - staleIDs.intersection(Set(result.items.map { $0.windowID.rawValue })).count,
            applied: result.applied + result.clamped - clampedHidden,
            failed: rawFailedIDs.count + clampedHidden + unreachableIDs.count,
            missing: unknown
        )
        eventLog.append(RoadieEventEnvelope(
            id: "restore_\(UUID().uuidString)",
            type: report.failed == 0 ? "restore.unhide_all_completed" : "restore.unhide_all_failed",
            scope: .restore,
            subject: AutomationSubject(kind: "snapshot", id: path),
            cause: .command,
            payload: [
                "attempted": .int(report.attempted),
                "applied": .int(report.applied),
                "failed": .int(report.failed),
                "clamped_hidden": .int(clampedHidden),
                "unreachable": .int(unreachableIDs.count),
                "failed_window_ids": .array(failedIDs.sorted().map { .int(Int($0)) }),
                "stale_window_ids": .array(staleIDs.sorted().map { .int(Int($0)) }),
                "native_fullscreen_skipped": .int(skippedNativeIDs.count),
                "unknown_frame": .int(report.missing)
            ]
        ))
        return report
    }

    /// Démarrage d'une instance (sous son verrou d'instance, avant le tiler) : si l'exécution
    /// précédente ne s'est pas arrêtée proprement, ses fenêtres masquées sont restaurées.
    /// Le marqueur passe à `pid` sous le verrou de reprise, AVANT la restauration faite hors
    /// verrou : une application figée ne bloque ni ce démarrage ni le watcher, et le watcher
    /// de l'instance précédente, qui trouve un marqueur repris, ne restaure pas une 2e fois.
    /// Si ce watcher restaure déjà (pid vivant dans le marqueur), le démarrage le laisse faire.
    public func startRun(pid: Int32, skipManagedInactiveStages: Bool = false) throws -> RestoreSafetyApplyResult? {
        let needsRecovery = try FileLock.withLock(path: recoveryLockPath) { () throws -> Bool in
            let markerResult = runMarkerResult()
            _ = try markRunStarted(pid: pid)
            switch markerResult {
            case .missing:
                return false
            case .corrupt:
                // Arrêt précédent inconnu (marqueur illisible, copie conservée) : restaurer par prudence.
                return true
            case .loaded(let marker):
                let recovering = marker.recoveryOwnerPID.map(ProcessLiveness.isAlive) ?? false
                return !marker.cleanExit && marker.pid != pid && !recovering
            }
        }
        return needsRecovery ? unhideAll(skipManagedInactiveStages: skipManagedInactiveStages) : nil
    }

    /// Arrêt volontaire : note la demande, restaure les fenêtres puis marque l'arrêt propre si
    /// aucune fenêtre connue n'est restée cachée (`failed` couvre aussi les membres
    /// introuvables sans preuve de fermeture). Sinon le marqueur reste « non propre » et le
    /// watcher (ou le prochain démarrage) retente.
    public func finishRun(pid: Int32) -> RestoreSafetyApplyResult {
        do {
            try FileLock.withLock(path: recoveryLockPath) {
                guard var marker = runMarker(), marker.pid == pid else { return }
                marker.shutdownRequestedAt = Date()
                try writeMarker(marker)
            }
        } catch {
            fputs("roadied: restore safety shutdown marker failed: \(error)\n", stderr)
        }
        let result = unhideAll()
        guard result.failed == 0 else { return result }
        do {
            try FileLock.withLock(path: recoveryLockPath) {
                if let marker = runMarker(), marker.pid != pid { return }
                _ = try markCleanExit(pid: pid)
            }
        } catch {
            fputs("roadied: restore safety clean exit failed: \(error)\n", stderr)
        }
        return result
    }

    /// Watcher : restaure si `pid` a disparu sans arrêt propre. Renvoie nil si rien à faire
    /// (arrêt propre, marqueur repris par une nouvelle instance, restauration déjà en cours).
    /// Le marqueur est réservé sous verrou, la restauration (AX) a lieu hors verrou, puis le
    /// marqueur est revérifié : il n'est marqué propre que s'il est toujours le nôtre.
    public func recoverAfterProcessExit(pid: Int32) throws -> RestoreSafetyApplyResult? {
        let owner = ProcessInfo.processInfo.processIdentifier
        let reserved = try FileLock.withLock(path: recoveryLockPath) { () throws -> RestoreSafetyRunMarker? in
            guard var marker = runMarker(), marker.pid == pid, !marker.cleanExit else { return nil }
            if let other = marker.recoveryOwnerPID, other != owner, ProcessLiveness.isAlive(other) {
                return nil
            }
            marker.recoveryOwnerPID = owner
            try writeMarker(marker)
            return marker
        }
        guard let reserved else { return nil }
        // Un rollback incomplet après un arrêt demandé doit être repris, sans inventer un
        // crash. Publier après réservation évite aussi un faux crash si le démarrage a gagné.
        if reserved.shutdownRequestedAt == nil {
            eventLog.append(RoadieEventEnvelope(
                id: "restore_\(UUID().uuidString)", type: "restore.crash_detected", scope: .restore,
                subject: AutomationSubject(kind: "process", id: String(pid)), cause: .system, payload: [:]
            ))
        }
        let result = unhideAll()
        try FileLock.withLock(path: recoveryLockPath) {
            guard var marker = runMarker(), marker.pid == pid, marker.recoveryOwnerPID == owner else { return }
            marker.recoveryOwnerPID = nil
            if result.failed == 0 { marker.cleanExitAt = Date() }
            try writeMarker(marker)
        }
        if reserved.shutdownRequestedAt == nil {
            eventLog.append(RoadieEventEnvelope(
                id: "restore_\(UUID().uuidString)", type: "restore.crash_completed", scope: .restore,
                subject: AutomationSubject(kind: "process", id: String(pid)), cause: .system,
                payload: [
                    "attempted": .int(result.attempted), "applied": .int(result.applied),
                    "failed": .int(result.failed), "missing": .int(result.missing)
                ]
            ))
        }
        return result
    }

    public func markRunStarted(pid: Int32) throws -> RestoreSafetyRunMarker {
        let marker = RestoreSafetyRunMarker(
            pid: pid,
            startedAt: Date(),
            cleanExitAt: nil,
            snapshotPath: path
        )
        try writeMarker(marker)
        return marker
    }

    public func markCleanExit(pid: Int32) throws -> RestoreSafetyRunMarker {
        var marker = runMarker() ?? RestoreSafetyRunMarker(
            pid: pid,
            startedAt: Date(),
            cleanExitAt: nil,
            snapshotPath: path
        )
        marker.pid = pid
        marker.cleanExitAt = Date()
        marker.snapshotPath = path
        try writeMarker(marker)
        eventLog.append(RoadieEventEnvelope(
            id: "restore_\(UUID().uuidString)",
            type: "restore.exit_completed",
            scope: .restore,
            subject: AutomationSubject(kind: "process", id: String(pid)),
            cause: .system,
            payload: ["snapshot_path": .string(path)]
        ))
        return marker
    }

    public func shouldRestoreAfterProcessExit(pid: Int32) -> Bool {
        guard let marker = runMarker(), marker.pid == pid else { return false }
        return !marker.cleanExit
    }

    public func status() -> RestoreSafetyStatus {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return RestoreSafetyStatus(path: url.path, exists: false, generatedAt: nil, windowCount: 0, sizeBytes: 0)
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
        let snapshot = try? loadSnapshot()
        return RestoreSafetyStatus(
            path: url.path,
            exists: true,
            generatedAt: snapshot?.generatedAt,
            windowCount: snapshot?.windows.count ?? 0,
            sizeBytes: size
        )
    }

    public func apply() throws -> RestoreSafetyApplyResult {
        // Génération ouverte à l'entrée de la commande (A13, T223).
        let generation = PlacementGeneration.shared.next()
        let restore = try loadSnapshot()
        let current = service.snapshot()
        let windowsByID = Dictionary(grouping: current.windows, by: { $0.window.id.rawValue })
        let savedByID = Dictionary(grouping: restore.windows, by: \.windowID)
        var mismatches = 0
        let commands = restore.windows.compactMap { item -> ApplyCommand? in
            guard let matches = windowsByID[item.windowID] else { return nil }
            guard savedByID[item.windowID]?.count == 1, matches.count == 1, let window = matches.first?.window,
                  let frame = item.frame(for: window) else {
                mismatches += 1
                return nil
            }
            var command = ApplyCommand(window: window, frame: Self.onScreen(frame, displays: current.displays))
            command.trigger = .restore
            return command
        }
        eventLog.append(RoadieEventEnvelope(
            id: "restore_\(UUID().uuidString)",
            type: "restore.apply_started",
            scope: .restore,
            subject: AutomationSubject(kind: "snapshot", id: path),
            cause: .command,
            payload: ["attempted": .int(commands.count)]
        ))
        let result = service.apply(ApplyPlan(commands: commands), generation: generation)
        let report = RestoreSafetyApplyResult(
            path: path,
            attempted: result.attempted,
            applied: result.applied,
            failed: result.failed,
            missing: restore.windows.count - commands.count,
            identityMismatches: mismatches
        )
        eventLog.append(RoadieEventEnvelope(
            id: "restore_\(UUID().uuidString)",
            type: report.failed == 0 ? "restore.apply_completed" : "restore.apply_failed",
            scope: .restore,
            subject: AutomationSubject(kind: "snapshot", id: path),
            cause: .command,
            payload: [
                "attempted": .int(report.attempted),
                "applied": .int(report.applied),
                "failed": .int(report.failed),
                "missing": .int(report.missing)
            ]
        ))
        return report
    }

    /// Verrou distinct de celui de `JSONPersistence` (`<marqueur>.lock`), non réentrant.
    private var recoveryLockPath: String { "\(markerPath).recovery.lock" }

    /// Vrai si deux listes portent les mêmes fenêtres restaurables (identifiant, application, bundle et
    /// cadre), indépendamment de l'ordre Z (focus) et des titres dynamiques (Lot D). O(n log n).
    static func hasSameRestorableState(_ previous: [RestoreSafetyWindow], _ sortedCurrent: [RestoreSafetyWindow]) -> Bool {
        guard previous.count == sortedCurrent.count else { return false }
        let sortedPrevious = previous.sorted { $0.windowID < $1.windowID }
        return zip(sortedPrevious, sortedCurrent).allSatisfy { lhs, rhs in
            lhs.windowID == rhs.windowID
                && lhs.pid == rhs.pid
                && lhs.appName == rhs.appName
                && lhs.bundleID == rhs.bundleID
                && lhs.frame == rhs.frame
        }
    }

    /// Dernière frame visible de chaque membre de stage (toutes stages confondues). Une frame
    /// masquée ou hors de tout écran présent (écran disparu) n'en est pas une. O(m).
    static func visibleMemberFrames(_ state: PersistentStageState, displays: [DisplaySnapshot]) -> [UInt32: PersistentStageMember] {
        var frames: [UInt32: PersistentStageMember] = [:]
        for scope in state.scopes {
            for stage in scope.stages {
                for member in stage.members where frames[member.windowID.rawValue] == nil {
                    guard isVisible(member.frame, displays: displays) else { continue }
                    frames[member.windowID.rawValue] = member
                }
            }
        }
        return frames
    }

    /// Membres des stages non affichées : stage inactive de son scope, ou scope d'un desktop
    /// qui n'est pas le desktop courant de son écran. Preuve explicite de masquage. O(m).
    static func hiddenStageMembers(_ state: PersistentStageState) -> [PersistentStageMember] {
        state.scopes.flatMap { scope -> [PersistentStageMember] in
            let desktopShown = state.currentDesktopID(for: scope.displayID) == scope.desktopID
            return scope.stages
                .filter { !desktopShown || $0.id != scope.activeStageID }
                .flatMap(\.members)
        }
    }

    /// Vrai si la frame n'est pas en position de masquage et que son centre tombe dans la zone
    /// visible d'un écran présent. O(d), d = nombre d'écrans.
    static func isVisible(_ frame: Rect, displays: [DisplaySnapshot]) -> Bool {
        let center = CGPoint(x: frame.cgRect.midX, y: frame.cgRect.midY)
        return !HiddenWindowPlacement.isHidden(frame.cgRect, in: displays)
            && displays.contains { $0.visibleFrame.cgRect.contains(center) }
    }

    private static func visibleFrames(of snapshot: RestoreSafetySnapshot?, displays: [DisplaySnapshot]) -> [UInt32: RestoreSafetyWindow] {
        var frames: [UInt32: RestoreSafetyWindow] = [:]
        for window in snapshot?.windows ?? [] where frames[window.windowID] == nil {
            guard isVisible(window.frame, displays: displays) else { continue }
            frames[window.windowID] = window
        }
        return frames
    }

    /// Garde la frame si son centre tombe sur un écran présent ; sinon la centre sur l'écran
    /// principal, réduite à sa zone visible. O(d), d = nombre d'écrans.
    static func onScreen(_ frame: Rect, displays: [DisplaySnapshot]) -> Rect {
        let center = CGPoint(x: frame.cgRect.midX, y: frame.cgRect.midY)
        guard !displays.contains(where: { $0.visibleFrame.cgRect.contains(center) }),
              let host = displays.first(where: \.isMain) ?? displays.first
        else { return frame }
        let visible = host.visibleFrame.cgRect
        let width = min(frame.width, Double(visible.width))
        let height = min(frame.height, Double(visible.height))
        return Rect(
            x: (Double(visible.midX) - width / 2).rounded(),
            y: (Double(visible.midY) - height / 2).rounded(),
            width: width,
            height: height
        )
    }

    private func writeMarker(_ marker: RestoreSafetyRunMarker) throws {
        let url = URL(fileURLWithPath: markerPath)
        try JSONPersistence.writeThrowing(marker, to: url) { encoder in
            encoder.dateEncodingStrategy = .iso8601
        }
    }

    public func runMarker() -> RestoreSafetyRunMarker? {
        if case .loaded(let marker) = runMarkerResult() { return marker }
        return nil
    }

    /// Marqueur absent, chargé ou illisible (FR-015), même schéma que `loadSnapshotResult` :
    /// un marqueur illisible est copié en `.corrupt-<date>` et signalé, jamais pris pour absent.
    private func runMarkerResult() -> JSONPersistence.LoadResult<RestoreSafetyRunMarker> {
        let url = URL(fileURLWithPath: markerPath)
        do {
            return .loaded(try JSONPersistence.loadThrowing(RestoreSafetyRunMarker.self, from: url) { decoder in
                decoder.dateDecodingStrategy = .iso8601
            })
        } catch {
            guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
            if case .loaded(let legacy) = JSONPersistence.loadResult(RestoreSafetyRunMarker.self, from: url) {
                return .loaded(legacy)
            }
            return .corrupt(error)
        }
    }

    /// Distingue snapshot absent, chargé ou illisible (FR-015). `JSONPersistence.loadResult`
    /// décode sans iso8601 : il n'est appelé qu'après l'échec du décodage, pour réutiliser le
    /// signalement commun (copie `.corrupt-<date>`, stderr, événement `state.load_failed`).
    private func loadSnapshotResult() -> JSONPersistence.LoadResult<RestoreSafetySnapshot> {
        let url = URL(fileURLWithPath: path)
        do {
            return .loaded(try loadSnapshot())
        } catch {
            guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
            if case .loaded(let legacy) = JSONPersistence.loadResult(RestoreSafetySnapshot.self, from: url) {
                return .loaded(legacy)
            }
            return .corrupt(error)
        }
    }

    private func loadSnapshot() throws -> RestoreSafetySnapshot {
        try JSONPersistence.loadThrowing(
            RestoreSafetySnapshot.self,
            from: URL(fileURLWithPath: path)
        ) { decoder in
            decoder.dateDecodingStrategy = .iso8601
        }
    }
}
