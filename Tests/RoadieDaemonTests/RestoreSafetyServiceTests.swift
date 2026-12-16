import CoreGraphics
import Foundation
import Testing
import RoadieAX
import RoadieCore
import RoadieDaemon

@Suite
struct RestoreSafetyServiceTests {
    @Test(arguments: [true, false])
    func manualRestoreSkipsReusedWindowID(sameApplication: Bool) throws {
        let provider = PowerUserProvider(windows: [powerWindow(1, x: 100)])
        let writer = PowerUserWriter(provider: provider)
        let stageStore = StageStore(path: tempPath("restore-safety-stage"))
        let snapshotService = SnapshotService(provider: provider, frameWriter: writer, stageStore: stageStore)
        _ = snapshotService.snapshot()

        let restorePath = tempPath("restore-safety")
        defer { try? FileManager.default.removeItem(atPath: restorePath) }
        let service = RestoreSafetyService(path: restorePath, service: snapshotService)

        let snapshot = try service.writeSnapshot()
        provider.snapshots[0].frame.x = 400
        provider.snapshots[0].pid = 222
        if !sameApplication {
            provider.snapshots[0].bundleID = "org.example.autre"
            provider.snapshots[0].appName = "Autre"
        }
        let status = service.status()
        let result = try service.apply()

        #expect(snapshot.windows.count == 1)
        #expect(status.exists)
        #expect(status.windowCount == 1)
        #expect(result.applied == 0)
        #expect(result.missing == 1)
        #expect(result.identityMismatches == 1)
        #expect(writer.frames[provider.snapshots[0].id] == nil)
    }


    @Test
    func legacyOwnerRequiresAnUnambiguousApplication() throws {
        let window = powerWindow(1, x: 100)
        #expect(window.matchesOwner(bundleID: "app.1", pid: nil))
        #expect(!window.matchesOwner(bundleID: "", pid: nil))
        #expect(!window.matchesOwner(bundleID: "other", pid: window.pid))
    }

    @Test(arguments: ["current", "legacy", "legacyChanged", "duplicate"])
    func writesStatusAndAppliesManualSnapshot(format: String) throws {
        let provider = PowerUserProvider(windows: [powerWindow(1, x: 100)])
        let writer = PowerUserWriter(provider: provider)
        let stageStore = StageStore(path: tempPath("restore-safety-stage"))
        let snapshotService = SnapshotService(provider: provider, frameWriter: writer, stageStore: stageStore)
        _ = snapshotService.snapshot()

        let restorePath = tempPath("restore-safety")
        defer { try? FileManager.default.removeItem(atPath: restorePath) }
        let service = RestoreSafetyService(path: restorePath, service: snapshotService)

        let snapshot = try service.writeSnapshot()
        if format != "current" {
            let url = URL(fileURLWithPath: restorePath)
            var document = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            var rows = try #require(document["windows"] as? [[String: Any]])
            if format.hasPrefix("legacy") { rows[0]["pid"] = nil }
            if format == "legacyChanged" { provider.snapshots[0].title = "Document différent" }
            if format == "duplicate" { rows.append(rows[0]) }
            document["windows"] = rows
            try JSONSerialization.data(withJSONObject: document).write(to: url)
        }
        provider.snapshots[0].frame.x = 400
        let status = service.status()
        let result = try service.apply()

        #expect(snapshot.windows.count == 1)
        #expect(status.exists)
        if format == "legacyChanged" {
            #expect(result.identityMismatches == 1)
            #expect(writer.frames.isEmpty)
            return
        }
        if format == "duplicate" {
            #expect(result.missing == 2)
            #expect(result.attempted == 0)
            #expect(writer.frames.isEmpty)
            return
        }
        #expect(status.windowCount == 1)
        #expect(result.applied == 1)
        #expect(writer.frames[provider.snapshots[0].id]?.x == 100)
    }

    @Test
    func cleanExitMarkerPreventsCrashRestore() throws {
        let provider = PowerUserProvider(windows: [powerWindow(1, x: 100)])
        let snapshotService = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider))
        let restorePath = tempPath("restore-marker")
        let markerPath = tempPath("restore-marker-run")
        defer {
            try? FileManager.default.removeItem(atPath: restorePath)
            try? FileManager.default.removeItem(atPath: markerPath)
        }
        let service = RestoreSafetyService(path: restorePath, markerPath: markerPath, service: snapshotService)

        _ = try service.markRunStarted(pid: 42)
        #expect(service.shouldRestoreAfterProcessExit(pid: 42))

        let marker = try service.markCleanExit(pid: 42)
        #expect(marker.cleanExit)
        #expect(!service.shouldRestoreAfterProcessExit(pid: 42))
    }

    /// Lot D : un changement de focus (ordre Z) ou de titre dynamique ne réécrit pas `restore.json` ;
    /// un changement de cadre écrit bien une nouvelle version triée par `windowID`.
    @Test
    func writeSnapshotSkipsZOrderAndTitleChurnAndSortsByWindowID() throws {
        var w1 = powerWindow(10, x: 0)
        var w2 = powerWindow(2, x: 500)
        let provider = PowerUserProvider(windows: [w1, w2])
        let writer = PowerUserWriter(provider: provider)
        let stageStore = StageStore(path: tempPath("restore-lot-d-stage"))
        let eventsPath = tempPath("restore-lot-d-events")
        let events = EventLog(path: eventsPath)
        let snapshotService = SnapshotService(
            provider: provider, frameWriter: writer, stageStore: stageStore, events: events
        )
        let restorePath = tempPath("restore-lot-d")
        defer {
            try? FileManager.default.removeItem(atPath: restorePath)
            try? FileManager.default.removeItem(atPath: eventsPath)
        }
        let service = RestoreSafetyService(path: restorePath, service: snapshotService, eventLog: events)

        let snapshotWrittenCount = {
            ((try? String(contentsOfFile: eventsPath, encoding: .utf8)) ?? "")
                .split(separator: "\n")
                .filter { $0.contains("\"restore.snapshot_written\"") }
                .count
        }
        let first = try service.writeSnapshot()
        #expect(first.windows.map(\.windowID) == [2, 10])
        let firstMtime = try FileManager.default.attributesOfItem(atPath: restorePath)[.modificationDate] as? Date

        // Inversion Z-order + titre dynamique : aucune réécriture disque ni nouvel événement.
        w1.title = "Terminal — build 42"
        w2.title = "Safari — onglet 2"
        provider.snapshots = [w2, w1]
        let second = try service.writeSnapshot()
        let secondMtime = try FileManager.default.attributesOfItem(atPath: restorePath)[.modificationDate] as? Date
        #expect(second.windows == first.windows)
        #expect(secondMtime == firstMtime)
        #expect(snapshotWrittenCount() == 1)

        // Changement réel de cadre : nouvelle écriture triée par windowID.
        w1.frame.x = 120
        provider.snapshots = [w2, w1]
        let third = try service.writeSnapshot()
        #expect(third.windows.map(\.windowID) == [2, 10])
        #expect(third.windows.first(where: { $0.windowID == 10 })?.frame.x == 120)
        #expect(snapshotWrittenCount() == 2)
    }
}

/// SPEC-016 T068 : restauration des fenêtres masquées et verrou d'instance.
@Suite
struct RestoreSafetyLifecycleTests {
    private let stage1 = StageID(rawValue: "1")
    private let stage2 = StageID(rawValue: "2")
    // Écran 0..1000 : la frame de masquage est au bord droit (x = 999).
    private let hiddenFrame = Rect(x: 999, y: 100, width: 300, height: 300)
    private let visibleFrame = Rect(x: 400, y: 100, width: 300, height: 300)

    private struct Fixture {
        let provider: PowerUserProvider
        let writer: PowerUserWriter
        let service: RestoreSafetyService
        let paths: [String]
    }

    /// Fenêtre 1 visible dans la stage active, fenêtre 2 masquée dans une stage inactive dont
    /// le membre garde la dernière frame visible.
    private func makeFixture() -> Fixture {
        let display = powerDisplay()
        var hidden = powerWindow(2, x: hiddenFrame.x)
        hidden.frame = hiddenFrame
        let provider = PowerUserProvider(displays: [display], windows: [powerWindow(1, x: 0), hidden])
        let writer = PowerUserWriter(provider: provider)
        let stagePath = tempPath("restore-lifecycle-stage")
        let restorePath = tempPath("restore-lifecycle")
        let markerPath = tempPath("restore-lifecycle-run")
        let stageStore = StageStore(path: stagePath)
        stageStore.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display.id, activeStageID: stage1, stages: [
                PersistentStage(id: stage1, members: [
                    PersistentStageMember(windowID: WindowID(rawValue: 1), bundleID: "app.1", title: "Window 1", frame: provider.snapshots[0].frame)
                ]),
                PersistentStage(id: stage2, members: [
                    PersistentStageMember(windowID: WindowID(rawValue: 2), bundleID: "app.2", title: "Window 2", frame: visibleFrame)
                ])
            ])
        ], activeDisplayID: display.id))
        let eventsPath = tempPath("restore-lifecycle-events")
        let events = EventLog(path: eventsPath)
        let snapshotService = SnapshotService(
            provider: provider,
            frameWriter: writer,
            config: RoadieConfig(),
            intentStore: LayoutIntentStore(path: tempPath("restore-lifecycle-intent")),
            stageStore: stageStore,
            events: events
        )
        let service = RestoreSafetyService(path: restorePath, markerPath: markerPath, service: snapshotService, eventLog: events)
        return Fixture(provider: provider, writer: writer, service: service, paths: [stagePath, restorePath, markerPath, eventsPath])
    }

    private func cleanup(_ fixture: Fixture) {
        for path in fixture.paths {
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    @Test
    func unhideAllRestoresHiddenWindowToMemberVisibleFrame() {
        let fixture = makeFixture()
        defer { cleanup(fixture) }

        let result = fixture.service.unhideAll()

        #expect(result.applied == 1)
        #expect(result.failed == 0)
        #expect(fixture.writer.frames[WindowID(rawValue: 2)] == visibleFrame)
        #expect(fixture.writer.frames[WindowID(rawValue: 1)] == nil)
    }

    @Test
    func snapshotNeverContainsHiddenFrame() throws {
        let fixture = makeFixture()
        defer { cleanup(fixture) }

        let snapshot = try fixture.service.writeSnapshot()

        let hiddenEntry = snapshot.windows.first { $0.windowID == 2 }
        #expect(hiddenEntry?.frame == visibleFrame)
        #expect(!snapshot.windows.contains { $0.frame.x == hiddenFrame.x })
    }

    @Test
    func finishRunMarksCleanExitOnlyAfterRestore() throws {
        let fixture = makeFixture()
        defer { cleanup(fixture) }
        _ = try fixture.service.markRunStarted(pid: 42)

        let result = fixture.service.finishRun(pid: 42)

        #expect(result.failed == 0)
        #expect(fixture.writer.frames[WindowID(rawValue: 2)] == visibleFrame)
        #expect(!fixture.service.shouldRestoreAfterProcessExit(pid: 42))
    }

    @Test
    func startRunRecoversUncleanPreviousRunBeforeTakingMarker() throws {
        let fixture = makeFixture()
        defer { cleanup(fixture) }
        _ = try fixture.service.markRunStarted(pid: 41)

        let recovery = try fixture.service.startRun(pid: 42)

        #expect(recovery?.applied == 1)
        #expect(fixture.writer.frames[WindowID(rawValue: 2)] == visibleFrame)
        #expect(fixture.service.runMarker()?.pid == 42)
        // Le watcher de l'instance 41 trouve un marqueur repris : il ne restaure pas une 2e fois.
        #expect(try fixture.service.recoverAfterProcessExit(pid: 41) == nil)
    }

    /// FR-015 / FR-037 : un marqueur illisible n'est pas pris pour « absent » ; il est copié
    /// et le démarrage restaure par prudence (audit QUAL-008).
    @Test
    func startRunRecoversWhenRunMarkerIsUnreadable() throws {
        let fixture = makeFixture()
        let markerPath = fixture.paths[2]
        let directory = (markerPath as NSString).deletingLastPathComponent
        let markerName = (markerPath as NSString).lastPathComponent
        let corruptCopies = {
            ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [])
                .filter { $0.hasPrefix("\(markerName).corrupt-") }
        }
        defer {
            cleanup(fixture)
            for name in corruptCopies() {
                try? FileManager.default.removeItem(atPath: (directory as NSString).appendingPathComponent(name))
            }
        }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: URL(fileURLWithPath: markerPath))

        let recovery = try fixture.service.startRun(pid: 42)

        #expect(recovery?.applied == 1)
        #expect(fixture.writer.frames[WindowID(rawValue: 2)] == visibleFrame)
        #expect(corruptCopies().count == 1)
        #expect(fixture.service.runMarker()?.pid == 42)
    }

    @Test
    func instanceLockRefusesSecondHolderEvenWithoutPidFile() throws {
        let component = "roadied-test-\(UUID().uuidString.prefix(8))"
        let lock = ComponentLockFile(component: component)
        try lock.acquire()
        defer { lock.release() }
        // Le refus vient du flock, pas du fichier PID.
        try FileManager.default.removeItem(atPath: ComponentLockFile.pidFilePath(for: component))

        let competing = ComponentLockFile(component: component)
        #expect(throws: ComponentLockError.self) { try competing.acquire() }

        lock.release()
        try competing.acquire()
        competing.release()
    }
}

/// Écriture AX scriptée : délègue à `PowerUserWriter`, sauf pour les fenêtres `unreachable`
/// (introuvables, renvoie nil) et celles de `actual` (cadre réellement obtenu imposé).
/// `beforeSetFrame` s'exécute avant chaque écriture (sonde de verrou, action concurrente).
final class ScriptedFrameWriter: WindowFrameWriting, @unchecked Sendable {
    let inner: PowerUserWriter
    var unreachable: Set<WindowID> = []
    var actual: [WindowID: Rect] = [:]
    var beforeSetFrame: ((WindowSnapshot) -> Void)?
    private(set) var requested: [WindowID: [Rect]] = [:]

    init(provider: PowerUserProvider) {
        inner = PowerUserWriter(provider: provider)
    }

    func setFrame(_ frame: CGRect, of window: WindowSnapshot) -> CGRect? {
        beforeSetFrame?(window)
        requested[window.id, default: []].append(Rect(frame))
        guard !unreachable.contains(window.id) else { return nil }
        _ = inner.setFrame(frame, of: window)
        return (actual[window.id] ?? Rect(frame)).cgRect
    }

    func focus(_ window: WindowSnapshot) -> Bool { inner.focus(window) }
}

/// SPEC-016 T209 / T214 : couverture de `unhideAll` et reprise hors verrou.
@Suite
struct RestoreSafetyCoverageTests {
    private let stage1 = StageID(rawValue: "1")
    private let stage2 = StageID(rawValue: "2")
    private let hiddenFrame = Rect(x: 999, y: 100, width: 300, height: 300)
    private let visibleFrame = Rect(x: 400, y: 100, width: 300, height: 300)
    private let alivePID = ProcessInfo.processInfo.processIdentifier
    // Au-delà de pid_max (99998 sur macOS) : kill(pid, 0) renvoie ESRCH.
    private let deadPID: Int32 = 2_000_000_000

    private struct Fixture {
        let provider: PowerUserProvider
        let writer: ScriptedFrameWriter
        let service: RestoreSafetyService
        let restorePath: String
        let markerPath: String
        let paths: [String]
    }

    /// Fenêtre 1 visible (stage active) ; `hiddenMember` est membre de la stage inactive 2.
    /// `liveWindows` complète la liste du provider (fenêtres listées à l'écran).
    private func makeFixture(
        displays: [DisplaySnapshot] = [powerDisplay()],
        liveWindows: [WindowSnapshot] = [],
        activeMembers: [PersistentStageMember] = [],
        hiddenMember: PersistentStageMember
    ) -> Fixture {
        let display = displays[0]
        let provider = PowerUserProvider(displays: displays, windows: [powerWindow(1, x: 0)] + liveWindows)
        let writer = ScriptedFrameWriter(provider: provider)
        let stagePath = tempPath("restore-coverage-stage")
        let restorePath = tempPath("restore-coverage")
        let markerPath = tempPath("restore-coverage-run")
        let eventsPath = tempPath("restore-coverage-events")
        let stageStore = StageStore(path: stagePath)
        stageStore.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display.id, activeStageID: stage1, stages: [
                PersistentStage(id: stage1, members: [
                    PersistentStageMember(windowID: WindowID(rawValue: 1), bundleID: "app.1", title: "Window 1", frame: provider.snapshots[0].frame, pid: 1)
                ] + activeMembers),
                PersistentStage(id: stage2, members: [hiddenMember])
            ])
        ], activeDisplayID: display.id))
        let events = EventLog(path: eventsPath)
        let snapshotService = SnapshotService(
            provider: provider,
            frameWriter: writer,
            config: RoadieConfig(),
            intentStore: LayoutIntentStore(path: tempPath("restore-coverage-intent")),
            stageStore: stageStore,
            events: events
        )
        let service = RestoreSafetyService(path: restorePath, markerPath: markerPath, service: snapshotService, eventLog: events)
        return Fixture(
            provider: provider,
            writer: writer,
            service: service,
            restorePath: restorePath,
            markerPath: markerPath,
            paths: [stagePath, restorePath, markerPath, eventsPath, "\(markerPath).recovery.lock"]
        )
    }

    private func member(_ id: UInt32, pid: Int32?, frame: Rect? = nil) -> PersistentStageMember {
        PersistentStageMember(windowID: WindowID(rawValue: id), bundleID: "app.\(id)", title: "Window \(id)", frame: frame ?? visibleFrame, pid: pid)
    }

    private func hiddenWindow(_ id: UInt32, frame: Rect) -> WindowSnapshot {
        var window = powerWindow(id, x: frame.x)
        window.pid = alivePID // même processus que le membre, sauf réattribution explicite
        window.frame = frame
        return window
    }

    private func cleanup(_ fixture: Fixture) {
        for path in fixture.paths {
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    /// Vrai si le verrou de reprise est libre à cet instant (sonde non bloquante).
    private func recoveryLockIsFree(_ markerPath: String) -> Bool {
        let fd = open("\(markerPath).recovery.lock", O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { return false }
        _ = flock(fd, LOCK_UN)
        return true
    }

    @Test
    func restoresInactiveMemberAbsentFromVisibleSnapshot() {
        let fixture = makeFixture(hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }

        let result = fixture.service.unhideAll()

        #expect(result.applied == 1)
        #expect(result.failed == 0)
        #expect(fixture.writer.requested[WindowID(rawValue: 2)] == [visibleFrame])
    }

    @Test(arguments: [false, true])
    func vanishedOrReusedCGIdentityIsNotRestored(reused: Bool) {
        let fixture = makeFixture(hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.provider.inventory = reused ? [WindowID(rawValue: 2): deadPID] : [:]
        fixture.writer.unreachable = [WindowID(rawValue: 2)]
        let result = fixture.service.unhideAll()
        #expect(result.failed == 0)
        #expect(result.attempted == 0)
        #expect(fixture.writer.requested[WindowID(rawValue: 2)] == nil)
    }

    @Test func memberPresentOnAnotherSpaceIsStillRestored() {
        let fixture = makeFixture(hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.provider.inventory = [WindowID(rawValue: 2): alivePID]
        let result = fixture.service.unhideAll()
        #expect(result.applied == 1)
        #expect(result.failed == 0)
        #expect(fixture.writer.requested[WindowID(rawValue: 2)] == [visibleFrame])
    }

    @Test(arguments: [false, true])
    func nativeFullscreenWindowIsNotResizedByUnhideAll(parked: Bool) {
        var native = hiddenWindow(2, frame: parked ? hiddenFrame : visibleFrame)
        native.isOnScreen = !parked
        native.furniture = WindowFurniture(isResizable: true, isNativeFullscreen: true)
        let fixture = makeFixture(liveWindows: [native], hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.writer.unreachable = [native.id]

        let result = fixture.service.unhideAll()

        #expect(result.attempted == 0)
        #expect(result.applied == 0)
        #expect(result.failed == 0)
        #expect(fixture.writer.requested[native.id] == nil)
    }

    @Test
    func absentNativeFullscreenMemberIsLeftToMacOS() {
        var native = member(2, pid: alivePID)
        native.presentationState = .nativeFullscreen
        let fixture = makeFixture(hiddenMember: native)
        defer { cleanup(fixture) }
        fixture.writer.unreachable = [native.windowID]

        let result = fixture.service.unhideAll()

        #expect(result.attempted == 0)
        #expect(result.failed == 0)
        #expect(fixture.writer.requested[native.windowID] == nil)
    }

    @Test(arguments: [true, false])
    func previousOwnerCannotPreventOffscreenRescue(skipInactive: Bool) {
        var old = member(2, pid: alivePID)
        old.presentationState = .nativeFullscreen
        var live = hiddenWindow(2, frame: hiddenFrame)
        live.bundleID = "org.example.autre"
        live.furniture = nil
        let fixture = makeFixture(liveWindows: [live], hiddenMember: old)
        defer { cleanup(fixture) }
        let result = fixture.service.unhideAll(skipManagedInactiveStages: skipInactive)
        #expect(result.applied == 1)
        #expect(fixture.writer.requested[live.id]?.first != visibleFrame)
    }

    @Test
    func parkedWindowThatLeftNativeFullscreenIsStillRestored() {
        var previousNative = member(2, pid: alivePID)
        previousNative.presentationState = .nativeFullscreen
        var parked = hiddenWindow(2, frame: hiddenFrame)
        parked.isOnScreen = false
        parked.furniture = WindowFurniture(isResizable: true, isNativeFullscreen: false)
        let fixture = makeFixture(liveWindows: [parked], hiddenMember: previousNative)
        defer { cleanup(fixture) }

        let result = fixture.service.unhideAll()

        #expect(result.applied == 1)
        #expect(result.failed == 0)
        #expect(fixture.writer.requested[parked.id] == [visibleFrame])
    }

    @Test
    func failedIntentionalShutdownKeepsRecoveryPendingWithoutCrashEvents() throws {
        let fixture = makeFixture(hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.writer.unreachable = [WindowID(rawValue: 2)]
        _ = try fixture.service.markRunStarted(pid: 42)

        let shutdown = fixture.service.finishRun(pid: 42)
        let marker = try #require(fixture.service.runMarker())
        let requestedAt = try #require(marker.shutdownRequestedAt)
        let recovery = try fixture.service.recoverAfterProcessExit(pid: 42)
        let events = try eventObjects(fixture)

        #expect(shutdown.failed == 1)
        #expect(requestedAt >= marker.startedAt)
        #expect(recovery?.failed == 1)
        #expect(fixture.service.runMarker()?.cleanExit == false)
        #expect(fixture.service.shouldRestoreAfterProcessExit(pid: 42))
        #expect(!events.contains { ($0["type"] as? String)?.hasPrefix("restore.crash_") == true })
        #expect(events.filter { $0["type"] as? String == "restore.unhide_all_failed" }.count == 2)

        fixture.writer.unreachable = []
        let retry = try fixture.service.startRun(pid: 43)
        #expect(retry?.applied == 1)
        #expect(retry?.failed == 0)
        #expect(fixture.service.runMarker()?.pid == 43)
    }

    @Test
    func realCrashStillReportsItsRecoveryAndRejectedWindow() throws {
        let fixture = makeFixture(hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.writer.unreachable = [WindowID(rawValue: 2)]
        _ = try fixture.service.markRunStarted(pid: 42)

        let recovery = try fixture.service.recoverAfterProcessExit(pid: 42)
        let events = try eventObjects(fixture)
        let failure = try #require(events.first { $0["type"] as? String == "restore.unhide_all_failed" })
        let payload = try #require(failure["payload"] as? [String: Any])

        #expect(recovery?.failed == 1)
        #expect(fixture.service.runMarker()?.cleanExit == false)
        #expect(events.contains { $0["type"] as? String == "restore.crash_detected" })
        #expect(events.contains { $0["type"] as? String == "restore.crash_completed" })
        #expect(payload["failed_window_ids"] as? [Int] == [2])
        #expect(payload["failed"] as? Int == 1)
    }

    @Test
    func missingMemberWithoutPIDIsIdentifiedInFailureDiagnostic() throws {
        let fixture = makeFixture(hiddenMember: member(2, pid: nil))
        defer { cleanup(fixture) }

        let result = fixture.service.unhideAll()
        let events = try eventObjects(fixture)
        let failure = try #require(events.first { $0["type"] as? String == "restore.unhide_all_failed" })
        let payload = try #require(failure["payload"] as? [String: Any])

        #expect(result.failed == 1)
        #expect(payload["failed_window_ids"] as? [Int] == [2])
        #expect(payload["unreachable"] as? Int == 1)
    }

    private func eventObjects(_ fixture: Fixture) throws -> [[String: Any]] {
        try String(contentsOfFile: fixture.paths[3], encoding: .utf8).split(separator: "\n").compactMap {
            try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]
        }
    }

    @Test
    func unreachableMemberOfLiveProcessBlocksCleanExit() throws {
        let fixture = makeFixture(hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.writer.unreachable = [WindowID(rawValue: 2)]
        _ = try fixture.service.markRunStarted(pid: 42)

        let result = fixture.service.finishRun(pid: 42)

        #expect(result.failed == 1)
        #expect(fixture.service.shouldRestoreAfterProcessExit(pid: 42))
    }

    @Test
    func memberWithoutPidAbsentFromSnapshotCountsAsNotRestored() throws {
        let fixture = makeFixture(hiddenMember: member(2, pid: nil))
        defer { cleanup(fixture) }
        _ = try fixture.service.markRunStarted(pid: 42)

        let result = fixture.service.finishRun(pid: 42)

        #expect(result.failed == 1)
        #expect(fixture.writer.requested[WindowID(rawValue: 2)] == nil)
        #expect(fixture.service.shouldRestoreAfterProcessExit(pid: 42))
    }

    @Test
    func memberOfDeadProcessIsClosedAndAllowsCleanExit() throws {
        let fixture = makeFixture(hiddenMember: member(2, pid: deadPID))
        defer { cleanup(fixture) }
        _ = try fixture.service.markRunStarted(pid: 42)

        let result = fixture.service.finishRun(pid: 42)

        #expect(result.attempted == 0)
        #expect(result.failed == 0)
        #expect(!fixture.service.shouldRestoreAfterProcessExit(pid: 42))
    }

    @Test
    func vanishedScreenDoesNotTransferOldPositionToAnotherOwner() {
        var live = hiddenWindow(2, frame: Rect(x: 1999, y: 100, width: 300, height: 300))
        live.pid += 1
        let fixture = makeFixture(liveWindows: [live], hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        let result = fixture.service.unhideAll()
        #expect(result.missing == 1)
        #expect(fixture.writer.requested[live.id]?.first != visibleFrame)
    }

    @Test
    func restoresMemberLeftAtEdgeOfVanishedRightDisplay() {
        // L'écran de droite (1000..2000) a disparu : x = 1999 n'est plus reconnu comme masqué.
        let stale = hiddenWindow(2, frame: Rect(x: 1999, y: 100, width: 300, height: 300))
        let fixture = makeFixture(liveWindows: [stale], hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }

        let result = fixture.service.unhideAll()

        #expect(result.applied == 1)
        #expect(result.failed == 0)
        // Le snapshot a pu recopier la frame hors écran dans le membre : la fenêtre revient alors
        // centrée sur l'écran restant, jamais à la position perdue.
        let requested = fixture.writer.requested[WindowID(rawValue: 2)]?.first
        #expect(requested.map { CGRect(x: 0, y: 0, width: 1000, height: 800).contains(CGPoint(x: $0.cgRect.midX, y: $0.cgRect.midY)) } == true)
    }

    /// T301 : voisine de la stage ACTIVE masquée par un zoom sur l'écran de droite, qui a disparu.
    /// Ni `isHidden` (bord d'un écran absent) ni la liste des stages non affichées ne la voient.
    private func zoomSiblingFixture() -> Fixture {
        let stale = hiddenWindow(3, frame: Rect(x: 1999, y: 100, width: 300, height: 300))
        return makeFixture(
            liveWindows: [stale],
            activeMembers: [member(3, pid: alivePID, frame: Rect(x: 600, y: 200, width: 300, height: 300))],
            hiddenMember: member(2, pid: deadPID)
        )
    }

    @Test
    func restoresActiveStageSiblingLeftOffAllDisplays() throws {
        let fixture = zoomSiblingFixture()
        defer { cleanup(fixture) }
        _ = try fixture.service.markRunStarted(pid: 42)

        let result = fixture.service.finishRun(pid: 42)

        #expect(result.applied == 1)
        #expect(result.failed == 0)
        #expect(fixture.writer.requested[WindowID(rawValue: 3)] == [Rect(x: 600, y: 200, width: 300, height: 300)])
        #expect(!fixture.service.shouldRestoreAfterProcessExit(pid: 42))
    }

    @Test
    func activeStageSiblingStillOffDisplaysBlocksCleanExit() throws {
        let fixture = zoomSiblingFixture()
        defer { cleanup(fixture) }
        fixture.writer.actual[WindowID(rawValue: 3)] = Rect(x: 1999, y: 100, width: 300, height: 300)
        _ = try fixture.service.markRunStarted(pid: 42)

        let result = fixture.service.finishRun(pid: 42)

        #expect(result.failed == 1)
        #expect(fixture.service.shouldRestoreAfterProcessExit(pid: 42))
    }

    @Test
    func clampedFrameStillHiddenCountsAsFailure() {
        let fixture = makeFixture(liveWindows: [hiddenWindow(2, frame: hiddenFrame)], hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.writer.actual[WindowID(rawValue: 2)] = hiddenFrame

        let result = fixture.service.unhideAll()

        #expect(result.applied == 0)
        #expect(result.failed == 1)
    }

    @Test
    func clampedButVisibleFrameCountsAsSuccess() {
        let fixture = makeFixture(liveWindows: [hiddenWindow(2, frame: hiddenFrame)], hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        fixture.writer.actual[WindowID(rawValue: 2)] = Rect(x: 450, y: 120, width: 200, height: 200)

        let result = fixture.service.unhideAll()

        #expect(result.applied == 1)
        #expect(result.failed == 0)
    }

    @Test
    func startRunRestoresOutsideRecoveryLock() throws {
        let fixture = makeFixture(liveWindows: [hiddenWindow(2, frame: hiddenFrame)], hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        _ = try fixture.service.markRunStarted(pid: 41)
        var lockFree = false
        var watcherResult: RestoreSafetyApplyResult?? = .none
        fixture.writer.beforeSetFrame = { _ in
            lockFree = recoveryLockIsFree(fixture.markerPath)
            // Le watcher de l'instance 41 se réveille pendant la restauration du démarrage.
            if lockFree { watcherResult = .some(try? fixture.service.recoverAfterProcessExit(pid: 41) ?? nil) }
        }

        let recovery = try fixture.service.startRun(pid: 42)

        #expect(lockFree)
        #expect(recovery?.applied == 1)
        // Marqueur déjà repris : le watcher ne restaure pas une 2e fois.
        #expect(watcherResult == .some(nil))
        #expect(fixture.writer.requested[WindowID(rawValue: 2)]?.count == 1)
        #expect(fixture.service.runMarker()?.pid == 42)
    }

    @Test
    func watcherRestoresOutsideLockAndKeepsMarkerTakenByNewInstance() throws {
        let fixture = makeFixture(liveWindows: [hiddenWindow(2, frame: hiddenFrame)], hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        _ = try fixture.service.markRunStarted(pid: 41)
        var lockFree = false
        var startRecovery: RestoreSafetyApplyResult?
        fixture.writer.beforeSetFrame = { _ in
            lockFree = recoveryLockIsFree(fixture.markerPath)
            // Redémarrage rapide pendant la restauration du watcher.
            if lockFree { startRecovery = try? fixture.service.startRun(pid: 43) }
        }

        let result = try fixture.service.recoverAfterProcessExit(pid: 41)

        #expect(lockFree)
        #expect(result?.applied == 1)
        // Restauration en cours par le watcher : le démarrage ne la relance pas.
        #expect(startRecovery == nil)
        #expect(fixture.writer.requested[WindowID(rawValue: 2)]?.count == 1)
        // Le marqueur repris par l'instance 43 n'est pas marqué propre par le watcher.
        #expect(fixture.service.runMarker()?.pid == 43)
        #expect(fixture.service.runMarker()?.cleanExit == false)
    }

    @Test
    func unreadableRestoreSnapshotIsKeptAndNeverOverwritten() throws {
        let fixture = makeFixture(hiddenMember: member(2, pid: alivePID))
        defer { cleanup(fixture) }
        let garbage = "{ not json"
        try garbage.write(toFile: fixture.restorePath, atomically: true, encoding: .utf8)
        let directory = (fixture.restorePath as NSString).deletingLastPathComponent
        let name = (fixture.restorePath as NSString).lastPathComponent
        defer {
            for entry in (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [] where entry.hasPrefix("\(name).corrupt-") {
                try? FileManager.default.removeItem(atPath: "\(directory)/\(entry)")
            }
        }

        #expect(throws: (any Error).self) { try fixture.service.writeSnapshot() }

        #expect(try String(contentsOfFile: fixture.restorePath, encoding: .utf8) == garbage)
        let backups = try FileManager.default.contentsOfDirectory(atPath: directory).filter { $0.hasPrefix("\(name).corrupt-") }
        #expect(backups.count == 1)
        // La restauration reste possible sans le snapshot illisible.
        #expect(fixture.service.unhideAll().failed == 0)
    }

    @Test
    func componentLockSurvivesConcurrentAcquireAndRelease() throws {
        let component = "roadied-test-\(UUID().uuidString.prefix(8))"
        let lock = ComponentLockFile(component: component)
        DispatchQueue.concurrentPerform(iterations: 64) { index in
            if index.isMultiple(of: 2) { try? lock.acquire() } else { lock.release() }
        }
        lock.release()

        // Aucun descripteur perdu ne garde le flock : un autre détenteur l'obtient.
        let competing = ComponentLockFile(component: component)
        try competing.acquire()
        competing.release()
    }

    @Test
    func unhideAllTreatsRetiredSpacelessWindowOfVisibleAppAsStaleNotFailed() throws {
        let display = powerDisplay()
        let provider = PowerUserProvider(displays: [display], windows: [powerWindow(1, x: 0)])
        provider.inventory = [WindowID(rawValue: 1): 1, WindowID(rawValue: 180_564): alivePID]
        let writer = ScriptedFrameWriter(provider: provider)
        writer.unreachable = [WindowID(rawValue: 180_564)]
        let stagePath = tempPath("spec159-retired-stage")
        let restorePath = tempPath("spec159-retired-restore")
        let markerPath = tempPath("spec159-retired-marker")
        let eventsPath = tempPath("spec159-retired-events")
        defer {
            for p in [stagePath, restorePath, markerPath, eventsPath, "\(markerPath).recovery.lock"] {
                try? FileManager.default.removeItem(atPath: p)
            }
        }
        let stageStore = StageStore(path: stagePath)
        stageStore.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display.id, activeStageID: stage1, stages: [
                PersistentStage(id: stage1, members: [member(1, pid: 1, frame: provider.snapshots[0].frame)]),
                PersistentStage(id: stage2, members: [member(180_564, pid: alivePID)]),
            ])
        ], activeDisplayID: display.id))
        let events = EventLog(path: eventsPath)
        let snapshotService = SnapshotService(provider: provider, frameWriter: writer, config: RoadieConfig(),
                                              stageStore: stageStore, events: events)

        // 1) App visible + aucun Space SkyLight (ex. AlDente) : fenêtre retirée → stale, pas d'échec.
        let retiredService = RestoreSafetyService(
            path: restorePath, markerPath: markerPath, service: snapshotService, eventLog: events,
            windowsWithoutSpace: { ids in ids }, isApplicationHidden: { _ in false }
        )
        let okReport = retiredService.unhideAll()
        #expect(okReport.failed == 0)

        // 2) App masquée : sans Space ne prouve pas la fermeture → reste un échec.
        let hiddenAppService = RestoreSafetyService(
            path: restorePath, markerPath: markerPath, service: snapshotService, eventLog: events,
            windowsWithoutSpace: { ids in ids }, isApplicationHidden: { _ in true }
        )
        #expect(hiddenAppService.unhideAll().failed == 1)

        // 3) Fenêtre encore sur un autre Space : pas dans `windowsWithoutSpace` → reste un échec.
        let otherSpaceService = RestoreSafetyService(
            path: restorePath, markerPath: markerPath, service: snapshotService, eventLog: events,
            windowsWithoutSpace: { _ in [] }, isApplicationHidden: { _ in false }
        )
        #expect(otherSpaceService.unhideAll().failed == 1)
    }
}
