import AppKit
import Foundation
import RoadieCore
import RoadieStages
import Testing
@testable import RoadieAX
@testable import RoadieDaemon

@Suite
struct Spec174PerformanceAndResilienceTests {
    private func tempPath(_ prefix: String) -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)")
            .path
    }

    @Test
    @MainActor
    func contentSelectionDragIgnoresGeometryUnlessTitlebarBorderOrFrameEvent() {
        let frame = CGRect(x: 100, y: 50, width: 1000, height: 800)
        let input = UserInputActivity(monitoring: true)
        input.observeGestures(target: { _ in (42, frame) }, onRelease: { _ in })

        // 1. Sélection de texte au centre sans événement AX -> ignorée.
        input.mouseDown(at: CGPoint(x: 600, y: 450))
        input.mouseDragged()
        #expect(input.currentGesture?.couldAffectWindowGeometry == false)
        input.mouseUp(leftButton: true)
        #expect(input.hasPendingDraggedGesture == true)
        #expect(input.hasPendingGeometryGesture == false)
        _ = input.takeGesture()

        // 2. Même clic au centre, mais macOS émet AXWindowMoved -> réconcilié !
        input.mouseDown(at: CGPoint(x: 600, y: 450))
        input.mouseDragged()
        input.noteWindowFrameEvent()
        #expect(input.currentGesture?.couldAffectWindowGeometry == true)
        input.mouseUp(leftButton: true)
        #expect(input.hasPendingGeometryGesture == true)
        _ = input.takeGesture()

        // 3. Clic en barre de titre (top 64 pt) -> réconcilié !
        input.mouseDown(at: CGPoint(x: 600, y: 80))
        input.mouseDragged()
        #expect(input.currentGesture?.couldAffectWindowGeometry == true)
        input.mouseUp(leftButton: true)
        #expect(input.hasPendingGeometryGesture == true)
        _ = input.takeGesture()

        // 4. Clic sur bordure (bande 12 pt) -> réconcilié !
        input.mouseDown(at: CGPoint(x: 1095, y: 450))
        input.mouseDragged()
        #expect(input.currentGesture?.couldAffectWindowGeometry == true)
        input.mouseUp(leftButton: true)
        #expect(input.hasPendingGeometryGesture == true)
        _ = input.takeGesture()
    }

    @Test
    func asyncBatchedEventLogFlushesOnTailAndExplicitFlushAll() throws {
        let path = tempPath("spec174-eventlog") + ".jsonl"
        defer {
            try? FileManager.default.removeItem(atPath: path)
            try? FileManager.default.removeItem(atPath: "\(path).lock")
        }
        let log = EventLog(path: path, asyncBatching: true)
        for index in 0..<10 {
            log.append(RoadieEvent(type: "batch_test", details: ["i": String(index)]))
        }
        // `tail` doit flusher de façon synchrone avant lecture.
        let initial = log.tail(limit: 20)
        #expect(initial.count == 10)

        for index in 10..<50 {
            log.append(RoadieEvent(type: "batch_test", details: ["i": String(index)]))
        }
        EventLog.flushAll()
        let all = log.tail(limit: 100)
        #expect(all.count == 50)
    }

    @Test
    func progressiveAXQuarantineBacksOff5Then15Then30AndResetsOnResponsive() {
        final class MutableClock: @unchecked Sendable {
            var current = Date(timeIntervalSince1970: 1_800_000_000)
        }
        let clock = MutableClock()
        let registry = AXUnresponsiveApps(now: { clock.current }, launchDateProvider: { _ in nil })
        let pid: pid_t = 9991

        // 1er timeout -> 5 s.
        #expect(registry.noteResult(.cannotComplete, pid: pid, elapsed: 0.30))
        clock.current = clock.current.addingTimeInterval(4)
        #expect(registry.isQuarantined(pid))
        clock.current = clock.current.addingTimeInterval(2)
        #expect(!registry.isQuarantined(pid))

        // 2e timeout consécutif -> 15 s.
        #expect(registry.noteResult(.cannotComplete, pid: pid, elapsed: 0.30))
        clock.current = clock.current.addingTimeInterval(10)
        #expect(registry.isQuarantined(pid))
        clock.current = clock.current.addingTimeInterval(6)
        #expect(!registry.isQuarantined(pid))

        // 3e timeout consécutif -> 30 s.
        #expect(registry.noteResult(.cannotComplete, pid: pid, elapsed: 0.30))
        clock.current = clock.current.addingTimeInterval(25)
        #expect(registry.isQuarantined(pid))
        clock.current = clock.current.addingTimeInterval(6)
        #expect(!registry.isQuarantined(pid))

        // Reprise de réactivité -> compteur remis à zéro (prochain timeout revient à 5 s).
        registry.markResponsive(pid)
        #expect(registry.noteResult(.cannotComplete, pid: pid, elapsed: 0.30))
        clock.current = clock.current.addingTimeInterval(6)
        #expect(!registry.isQuarantined(pid))
    }

    @Test
    func restoreSafetyStartRunSkipsManagedInactiveStagesWhileRecoveringOrphans() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("spec174-restore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let display = powerDisplay("spec174-main", index: 1, x: 0)
        let hiddenPos = HiddenWindowPlacement.frame(
            for: CGRect(x: 100, y: 100, width: 700, height: 500),
            on: display,
            among: [display]
        )
        let activeWin = powerWindow(1, x: 100, y: 100, width: 700, height: 500)
        var inactiveWin = powerWindow(2, x: hiddenPos.minX, y: hiddenPos.minY, width: 700, height: 500)
        inactiveWin.pid = 7002
        var orphanHiddenWin = powerWindow(3, x: hiddenPos.minX, y: hiddenPos.minY, width: 600, height: 400)
        orphanHiddenWin.pid = 7003

        let store = StageStore(path: dir.appendingPathComponent("stages.json").path)
        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display.id, activeStageID: StageID(rawValue: "1"), stages: [
                PersistentStage(id: StageID(rawValue: "1"), name: "Work", members: [
                    PersistentStageMember(windowID: activeWin.id, bundleID: activeWin.bundleID, title: activeWin.title, frame: activeWin.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "4"), name: "Stage 4", members: [
                    PersistentStageMember(windowID: inactiveWin.id, bundleID: inactiveWin.bundleID, title: inactiveWin.title, frame: Rect(x: 120, y: 120, width: 700, height: 500), pid: inactiveWin.pid)
                ])
            ])
        ], activeDisplayID: display.id))

        let provider = PowerUserProvider(displays: [display], windows: [activeWin, inactiveWin, orphanHiddenWin])
        let writer = PowerUserWriter(provider: provider)
        let service = SnapshotService(provider: provider, frameWriter: writer, config: RoadieConfig(), stageStore: store)
        let restore = RestoreSafetyService(
            path: dir.appendingPathComponent("restore.json").path,
            markerPath: dir.appendingPathComponent("restore-run.json").path,
            service: service,
            eventLog: EventLog(path: dir.appendingPathComponent("events.jsonl").path)
        )
        // Simuler une instance précédente arrêtée sans sortie propre.
        _ = try restore.markRunStarted(pid: 111)

        let recovery = try #require(try restore.startRun(pid: 222, skipManagedInactiveStages: true))
        // Seule la fenêtre orpheline (3) est restaurée ; la stage inactive (2) n'explose pas sur l'écran !
        #expect(recovery.attempted == 1)
        #expect(recovery.applied == 1)
        let afterRestartInactive = try #require(provider.windows().first { $0.id == inactiveWin.id })
        #expect(HiddenWindowPlacement.isHidden(afterRestartInactive.frame.cgRect, in: [display]))
        let afterRestartOrphan = try #require(provider.windows().first { $0.id == orphanHiddenWin.id })
        #expect(!HiddenWindowPlacement.isHidden(afterRestartOrphan.frame.cgRect, in: [display]))

        // Un `unhideAll()` complet (arrêt définitif / crash watcher) restaure toujours 100 % des fenêtres.
        let fullRestore = restore.unhideAll(skipManagedInactiveStages: false)
        #expect(fullRestore.applied == 1)
        let afterFullInactive = try #require(provider.windows().first { $0.id == inactiveWin.id })
        #expect(!HiddenWindowPlacement.isHidden(afterFullInactive.frame.cgRect, in: [display]))
    }

    @Test
    @MainActor
    func railThumbnailStoreThrottlesParkedWindowsOnlyWhenAlreadyCached() {
        let store = RailThumbnailStore()
        let member = PersistentStageMember(
            windowID: WindowID(rawValue: 777),
            bundleID: "com.google.Chrome",
            title: "Tab",
            frame: Rect(x: 0, y: 0, width: 800, height: 600)
        )
        let now = Date()
        // Sans image en cache : due immédiatement même si la fenêtre est parquée.
        #expect(store.isDue(member, now: now, isParked: true))
        store.purgeDetailedCache()
        #expect(store.detailedImage(for: member.windowID) == nil)
    }
}
