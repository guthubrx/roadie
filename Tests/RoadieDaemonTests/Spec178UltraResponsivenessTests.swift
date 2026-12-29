import Foundation
import os
import RoadieCore
import RoadieStages
import Testing
@testable import RoadieAX
@testable import RoadieDaemon

@Suite
struct Spec178UltraResponsivenessTests {
    private func tempPath(_ prefix: String) -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)")
            .path
    }

    @Test
    func animationsConfigSupportsSnappyProfileAndStageSceneDefaultFalse() throws {
        let defaults = AnimationsConfig()
        #expect(defaults.stageScene == false)

        let toml = """
        [fx.animations]
        enabled = true
        profile = "snappy"
        stage_scene = true
        """
        let dir = URL(fileURLWithPath: tempPath("178-config"), isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("roadies.toml")
        try toml.write(to: file, atomically: true, encoding: .utf8)

        let loaded = try RoadieConfigLoader.load(from: file.path)
        #expect(loaded.fx.animations.enabled == true)
        #expect(loaded.fx.animations.profile == "snappy")
        #expect(loaded.fx.animations.stageScene == true)

        let policy = loaded.fx.animations.policy(for: .move)
        #expect(policy.enabled == true)
        #expect(policy.duration == 0.08)
        #expect(policy.curve == .easeOut)
    }

    @Test
    @MainActor
    func stageSwitchReconcilesSnapshotInMemoryWithoutSecondAXScan() throws {
        final class CountingProvider: SystemSnapshotProviding, @unchecked Sendable {
            let scans = OSAllocatedUnfairLock(initialState: 0)
            let w1 = powerWindow(1, x: 0, y: 0, width: 1000, height: 800)
            let w2 = powerWindow(2, x: 5000, y: 0, width: 1000, height: 800)
            func permissions(prompt: Bool) -> PermissionSnapshot { .init(accessibilityTrusted: true) }
            func displays() -> [DisplaySnapshot] { [powerDisplay()] }
            func windows() -> [WindowSnapshot] {
                scans.withLock { $0 += 1 }
                return [w1, w2]
            }
            func existingWindowPIDs() -> [WindowID: Int32]? { [w1.id: w1.pid, w2.id: w2.pid] }
        }
        let provider = CountingProvider()
        let store = StageStore(path: tempPath("178-stage-switch"))
        let display = powerDisplay()
        let desktop = DesktopID(rawValue: 1)
        store.save(PersistentStageState(
            scopes: [
                PersistentStageScope(
                    displayID: display.id,
                    desktopID: desktop,
                    activeStageID: StageID(rawValue: "1"),
                    stages: [
                        PersistentStage(id: StageID(rawValue: "1"), mode: .float, focusedWindowID: provider.w1.id, members: [
                            PersistentStageMember(windowID: provider.w1.id, bundleID: provider.w1.bundleID, title: provider.w1.title, frame: provider.w1.frame, pid: provider.w1.pid)
                        ]),
                        PersistentStage(id: StageID(rawValue: "2"), mode: .float, focusedWindowID: provider.w2.id, members: [
                            PersistentStageMember(windowID: provider.w2.id, bundleID: provider.w2.bundleID, title: provider.w2.title, frame: Rect(x: 0, y: 0, width: 1000, height: 800), pid: provider.w2.pid)
                        ]),
                    ]
                )
            ],
            activeDisplayID: display.id
        ))
        let service = SnapshotService(
            provider: provider,
            config: RoadieConfig(),
            intentStore: LayoutIntentStore(path: tempPath("178-intents")),
            stageStore: store,
            events: EventLog(path: tempPath("178-events"))
        )
        let commands = StageCommandService(service: service, store: store, events: EventLog(path: tempPath("178-stage-events")))
        let result = commands.switchTo("2")
        #expect(result.changed)
        // Spec 178 : un seul relevé AX au départ de switchTo (reconciledSnapshot réutilise les fenêtres en mémoire).
        #expect(provider.scans.withLock { $0 } == 1)
    }

    @Test
    @MainActor
    func frameTransitionRuntimeDirectStageSwitchSkipsSceneCaptureWhenStageSceneDisabled() async throws {
        let f = try Drag143Fixture(); defer { f.clean() }; f.live.invalidate()
        let path = try #require(f.configService.state.activePath)
        try "[fx.animations]\nenabled=true\nprofile=\"snappy\"\nstage_scene=false\n".write(toFile: path, atomically: true, encoding: .utf8)
        _ = f.configService.reload(path: path)

        var captures = 0
        let runtime = FrameTransitionRuntime(
            generations: f.generations,
            presentsScenes: false,
            sceneCapture: { _ in captures += 1; return nil },
            isMouseDown: { false },
            isCongested: { false }
        )
        defer { runtime.cancel() }
        let window = f.context.snapshot.windows[0].window
        let display = powerDisplay()
        let scene = StageSceneContext(display: display, frame: display.visibleFrame.cgRect, stationary: [])
        let result = runtime.schedule(
            ApplyPlan(commands: [ApplyCommand(window: window, frame: f.target)]),
            service: f.service,
            generation: f.generations.current,
            action: .stage,
            transitionDirection: .up,
            stageScene: scene
        )
        #expect(result?.deferred == 1)
        #expect(await f.waitFor { !runtime.isHoldingLayout })
        #expect(captures == 0)
        #expect(f.backend.writes.count == 1)
        #expect(f.backend.frame(window.id) == f.target.cgRect)
    }

    @Test
    @MainActor
    func scheduleImmediateAsyncDispatchesPrioritizedBatchOffMainActor() async throws {
        let f = try Drag143Fixture(); defer { f.clean() }; f.live.invalidate()
        let runtime = FrameTransitionRuntime(generations: f.generations, presentsScenes: false, isMouseDown: { false })
        defer { runtime.cancel() }
        let window = f.context.snapshot.windows[0].window
        let result = runtime.scheduleImmediateAsync(
            ApplyPlan(commands: [ApplyCommand(window: window, frame: f.target)]),
            service: f.service,
            generation: f.generations.current
        )
        #expect(result?.deferred == 1)
        #expect(await f.waitFor { !runtime.isHoldingLayout })
        #expect(f.backend.frame(window.id) == f.target.cgRect)
    }

    @Test
    func switcherInstantProvisionalDecisionOnlyRunsOutsideTestsWithEntries() {
        #expect(WindowSwitcherController.shouldPresentImmediatelyFromCache(isRunningTests: false, provisionalCount: 3))
        #expect(!WindowSwitcherController.shouldPresentImmediatelyFromCache(isRunningTests: false, provisionalCount: 0))
        #expect(!WindowSwitcherController.shouldPresentImmediatelyFromCache(isRunningTests: true, provisionalCount: 3))
    }

    @Test
    @MainActor
    func asyncSwitcherActivationFailureNeverLeavesZombieSessionOrBlocksReopen() {
        let service = SnapshotService(
            provider: PowerUserProvider(windows: [powerWindow(1, x: 0), powerWindow(2, x: 500)]),
            config: RoadieConfig(),
            intentStore: LayoutIntentStore(path: tempPath("178-zombie-intents")),
            stageStore: StageStore(path: tempPath("178-zombie-stages")),
            events: EventLog(path: tempPath("178-zombie-events")),
            persistStateChanges: false
        )
        let controller = WindowSwitcherController(service: service)
        defer { controller.stop() }

        // 1. Un échec `context changed` après fermeture ne rouvre pas et ne laisse aucune session fantôme.
        controller.handleAsyncActivationResult(
            .failure("switcher activate: context changed, retry selection"),
            profileID: "default",
            windowID: WindowID(rawValue: 2)
        )
        #expect(!controller.hasAnySession)
        // Une ouverture ultérieure fonctionne immédiatement.
        controller.cycle(profileID: nil, backwards: false, hold: "cmd")
        #expect(controller.hasActiveLiveSession)
        controller.handleEscape()
        #expect(!controller.hasAnySession)

        // 2. Un vrai échec d'activation rouvre une session complète (panneau + annulation fonctionnelle),
        //    jamais une ancienne session fermée avec `panel == nil`.
        controller.handleAsyncActivationResult(
            .failure("switcher activate: window refused"),
            profileID: "default",
            windowID: WindowID(rawValue: 2)
        )
        #expect(!controller.hasAnySession || controller.hasActiveLiveSession)
        controller.cancel()
        #expect(!controller.hasAnySession)
        // Et un nouveau cycle reste parfaitement ouvrable ensuite.
        controller.cycle(profileID: nil, backwards: false, hold: "cmd")
        #expect(controller.hasActiveLiveSession)
        controller.cancel()
        #expect(!controller.hasAnySession)
    }
}
