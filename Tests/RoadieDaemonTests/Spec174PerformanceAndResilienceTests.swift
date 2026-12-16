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

    @Test
    func borderStripLayoutProducesFourNonOverlappingStripsWithMassiveAreaReduction() throws {
        let expanded = CGRect(x: 100, y: 50, width: 1838, height: 1608)
        let strips = BorderStripLayout.compute(
            expanded: expanded,
            thickness: 4,
            cornerRadius: 12,
            hasGroupLabel: false
        )
        #expect(strips.count == 4)
        for i in strips.indices {
            for j in (i + 1)..<strips.count {
                #expect(!strips[i].frame.intersects(strips[j].frame))
            }
        }
        let union = strips.reduce(CGRect.null) { $0.union($1.frame) }
        #expect(union == expanded)
        let stripArea = strips.reduce(0.0) { $0 + Double($1.frame.width * $1.frame.height) }
        let fullArea = Double(expanded.width * expanded.height)
        // Moins de 5 % de la surface initiale (~97 % d'économie mémoire graphique).
        #expect(stripArea < fullArea * 0.05)

        // Avec pastille de groupe : la bande haute contient intégralement la géométrie de la pastille.
        let withPill = BorderStripLayout.compute(
            expanded: expanded,
            thickness: 4,
            cornerRadius: 12,
            hasGroupLabel: true
        )
        let topStrip = try #require(withPill.first { $0.hostsGroupPill })
        let pillGeom = try #require(BorderGroupPill.geometry(
            bounds: CGRect(origin: .zero, size: expanded.size),
            thickness: 4,
            textSize: CGSize(width: 80, height: 14)
        ))
        let pillInScreen = pillGeom.pill.offsetBy(dx: expanded.minX, dy: expanded.minY)
        #expect(topStrip.frame.contains(pillInScreen))

        // Fenêtre minuscule : repli propre sur 1 bande unique.
        let tiny = CGRect(x: 0, y: 0, width: 60, height: 30)
        let tinyStrips = BorderStripLayout.compute(expanded: tiny, thickness: 4, cornerRadius: 12, hasGroupLabel: false)
        #expect(tinyStrips.count == 1)
        #expect(tinyStrips[0].frame == tiny)
    }

    @Test
    func railRuntimeStateStoreCachesReadsAndRefreshesOnMutation() throws {
        let dir = URL(fileURLWithPath: tempPath("spec174-rail-state"), isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("rail.json").path

        let store = RailRuntimeStateStore(path: path)
        let displayID = DisplayID(rawValue: "display-1")
        #expect(store.load().visibleWidths.isEmpty)

        store.setVisibleWidth(148, for: displayID)
        #expect(store.load().visibleWidths[displayID.rawValue] == 148)
        #expect(store.load().visibleWidths[displayID.rawValue] == 148)

        let secondStore = RailRuntimeStateStore(path: path)
        secondStore.setVisibleWidth(12, for: displayID)
        #expect(store.load().visibleWidths[displayID.rawValue] == 12)
    }

    @Test
    @MainActor
    func tickSchedulerReleaseWithoutGesturePreservesPendingCauseInsteadOfInjectingDrag() {
        @MainActor final class HarnessState {
            var now = Date(timeIntervalSince1970: 1_000)
            var blocked = true
            var scheduled: [(TimeInterval, @MainActor @Sendable () -> Void)] = []
            var fired: [String] = []
        }
        let state = HarnessState()
        let scheduler = TickScheduler(
            tick: { cause in
                state.fired.append(cause)
                return MaintenanceTick(commands: 0, applied: 0, clamped: 0, failed: 0)
            },
            nextDeadline: { _ in nil },
            isBlocked: { state.blocked },
            now: { state.now },
            schedule: { delay, block in
                state.scheduled.append((delay, block))
                return { MainActor.assumeIsolated { state.scheduled.removeAll() } }
            },
            events: nil
        )
        scheduler.request(cause: "ax:didActivateApplication")
        #expect(state.fired.isEmpty)

        state.blocked = false
        scheduler.buttonsReleased(gestureEnded: false)
        if let next = state.scheduled.last {
            state.now = state.now.addingTimeInterval(next.0)
            state.scheduled.removeAll()
            next.1()
        }
        #expect(state.fired == ["ax:didActivateApplication"])
    }

    @Test
    func railThumbnailProcessCapturedImageRejectsBlankAndDetachesNonBlankOffMainActor() async throws {
        func makeSolidImage(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) throws -> CGImage {
            let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            let ctx = try #require(CGContext(
                data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: info
            ))
            let color = try #require(CGColor(colorSpace: colorSpace, components: [r, g, b, a]))
            ctx.setFillColor(color)
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            return try #require(ctx.makeImage())
        }

        let black = try makeSolidImage(r: 0, g: 0, b: 0, a: 1)
        let colored = try makeSolidImage(r: 0.2, g: 0.5, b: 0.9, a: 1)
        let rejected = await RailThumbnailStore.processCapturedImage(black)
        let accepted = await RailThumbnailStore.processCapturedImage(colored)
        #expect(rejected == nil)
        #expect(accepted?.width == 64)
        #expect(accepted?.height == 64)
    }

    @Test
    @MainActor
    func dividerResizeRuntimeDisablesPollingInQuietMonolithicModeAndLauncherRecentFilesIsBounded() {
        #expect(LauncherRecentFiles.maxCachedEntries == 2_000)
        let display = DisplaySnapshot(
            id: DisplayID(rawValue: "display-1"),
            index: 1,
            name: "Main",
            frame: Rect(x: 0, y: 0, width: 1600, height: 1000),
            visibleFrame: Rect(x: 0, y: 25, width: 1600, height: 975),
            isMain: true
        )
        let provider = PowerUserProvider(displays: [display], windows: [])
        let writer = PowerUserWriter(provider: provider)
        let service = SnapshotService(provider: provider, frameWriter: writer, config: RoadieConfig())
        service.enableQuietReaderReuse(cap: 60)

        let runtime = DividerResizeRuntime(service: service)
        runtime.start()
        defer { runtime.stop() }
        // En mode monolithique (`isQuietReaderReuseEnabled`), aucun timer 0,15 s permanent.
        #expect(!runtime.isPollingFallbackActive)
    }
}
