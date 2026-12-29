import CoreFoundation
import Foundation
import os
import RoadieCore
import RoadieStages
import Testing
@testable import RoadieAX
@testable import RoadieDaemon

@Suite
struct Spec177HighLoadArchitectureTests {
    private func tempPath(_ prefix: String) -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)")
            .path
    }

    @Test
    func congestionMonitorActivatesOnHighLatencyOrLoadAndRecoversAutomatically() {
        let clockLock = OSAllocatedUnfairLock(initialState: Date(timeIntervalSince1970: 10_000))
        let loadLock = OSAllocatedUnfairLock(initialState: 0.4)
        let monitor = SystemCongestionMonitor(
            clock: { clockLock.withLock { $0 } },
            loadRatioProvider: { loadLock.withLock { $0 } }
        )

        #expect(!monitor.isCongested)

        // Observation AX > 150 ms -> congestion active pendant 3 s.
        monitor.recordObservation(durationMs: 220)
        #expect(monitor.isCongested)

        clockLock.withLock { $0 = $0.addingTimeInterval(3.5) }
        #expect(!monitor.isCongested)

        // Écriture AX > 80 ms -> congestion active.
        monitor.recordAXWrite(durationMs: 95)
        #expect(monitor.isCongested)

        clockLock.withLock { $0 = $0.addingTimeInterval(3.5) }
        #expect(!monitor.isCongested)

        // Charge CPU >= 1.5x le nombre de cœurs (après la fenêtre d'échantillonnage 2 s) -> congestion active.
        loadLock.withLock { $0 = 2.1 }
        clockLock.withLock { $0 = $0.addingTimeInterval(2.1) }
        #expect(monitor.isCongested)

        loadLock.withLock { $0 = 0.5 }
        clockLock.withLock { $0 = $0.addingTimeInterval(3.5) }
        #expect(!monitor.isCongested)
    }

    @Test
    @MainActor
    func producerSnapshotSurvivesPassiveObservationBumpAndSlowMainResume() async throws {
        let nowLock = OSAllocatedUnfairLock(initialState: Date(timeIntervalSince1970: 20_000))
        final class PassiveBumpProvider: SystemSnapshotProviding, @unchecked Sendable {
            var onScan: (() -> Void)?
            func permissions(prompt: Bool) -> PermissionSnapshot { .init(accessibilityTrusted: true) }
            func displays() -> [DisplaySnapshot] { [powerDisplay()] }
            func windows() -> [WindowSnapshot] {
                onScan?()
                return [powerWindow(1, x: 100)]
            }
            func existingWindowPIDs() -> [WindowID: Int32]? { [WindowID(rawValue: 1): 100] }
        }
        let provider = PassiveBumpProvider()
        let service = SnapshotService(
            provider: provider,
            config: RoadieConfig(),
            intentStore: LayoutIntentStore(path: tempPath("177-intents")),
            stageStore: StageStore(path: tempPath("177-stages")),
            events: EventLog(path: tempPath("177-events")),
            persistStateChanges: false,
            clock: { nowLock.withLock { $0 } }
        )
        // 1. Reprise tardive sur `@MainActor` (400 ms > 150 ms) sans mutation : le relevé reste valide.
        provider.onScan = {
            nowLock.withLock { $0 = $0.addingTimeInterval(0.4) }
        }
        let slowResume = await service.readerSnapshot(followFocus: true, producerCycle: 60)
        #expect(slowResume != nil)
        #expect(slowResume?.windows.count == 1)

        // 2. Bruit AX passif pendant le relevé : rejet au premier essai (contrat Spec 149),
        //    acceptation en reprise (`allowConcurrentObservationChange: true`) sans spirale d'échecs.
        provider.onScan = {
            service.noteObservationChange()
            nowLock.withLock { $0 = $0.addingTimeInterval(0.4) }
        }
        let firstAttempt = await service.readerSnapshot(followFocus: true, producerCycle: 60)
        #expect(firstAttempt == nil)
        let retryAttempt = await service.readerSnapshot(
            followFocus: true,
            producerCycle: 60,
            allowConcurrentObservationChange: true
        )
        #expect(retryAttempt != nil)
        #expect(retryAttempt?.windows.count == 1)
    }

    @Test
    func observationTimeoutExceedsSlowCallThresholdForReliableQuarantine() {
        #expect(Double(AXMessaging.observationTimeout) > AXUnresponsiveApps.slowCallThreshold)
        #expect(AXAttributeCache.volatileTTL == 60.0)
    }

    @Test
    func dedicatedEventTapThreadStartsHostsSourceAndStopsCleanly() {
        let thread = DedicatedEventTapThread.shared
        var context = CFRunLoopSourceContext()
        let source = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &context)!
        #expect(thread.addSource(source))
        #expect(thread.isRunning)
        thread.removeSource(source)
        CFRunLoopSourceInvalidate(source)
    }

    @Test
    func stageStoreInMemoryAsyncPersistenceMutatesFastFlushesAndDetectsExternalEdits() throws {
        let dir = URL(fileURLWithPath: tempPath("177-stage-store"), isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileURL = dir.appendingPathComponent("stages.json")
        let store = StageStore(path: fileURL.path)

        StageStore.enableInMemoryAsyncPersistence(for: fileURL)
        defer { StageStore.disableInMemoryAsyncPersistence(for: fileURL) }

        let stampBefore = StageStore.effectiveStamp(for: fileURL)
        try store.mutateChecked { state in
            state.activeDisplayID = DisplayID(rawValue: "display-177")
        }
        let stampAfter = StageStore.effectiveStamp(for: fileURL)
        #expect(stampAfter != stampBefore)
        #expect(store.state().activeDisplayID == DisplayID(rawValue: "display-177"))

        // Vidange synchrone sur disque : parité exacte avec une lecture directe JSONPersistence.
        StageStore.flushAll()
        let onDisk = JSONPersistence.load(PersistentStageState.self, from: fileURL, default: PersistentStageState())
        #expect(onDisk.activeDisplayID == DisplayID(rawValue: "display-177"))

        // Modification externe sur disque : rechargée automatiquement à la lecture suivante.
        var external = onDisk
        external.activeDisplayID = DisplayID(rawValue: "display-external")
        try JSONPersistence.writeThrowing(external, to: fileURL)
        // Garantir une date mtime distincte même sur horloge système rapide.
        let future = Date().addingTimeInterval(2)
        try FileManager.default.setAttributes([.modificationDate: future], ofItemAtPath: fileURL.path)
        #expect(store.state().activeDisplayID == DisplayID(rawValue: "display-external"))
    }

    @Test
    func readOnlyBackgroundQueryDetectionAndIncomingBeforeHidingOrder() {
        #expect(CLICommandRouter.isReadOnlyBackgroundQuery(["query", "stages", "--json"]))
        #expect(CLICommandRouter.isReadOnlyBackgroundQuery(["query", "state"]))
        #expect(!CLICommandRouter.isReadOnlyBackgroundQuery(["query", "--help"]))
        #expect(!CLICommandRouter.isReadOnlyBackgroundQuery(["stage", "switch", "2"]))

        let w1 = powerWindow(1, x: 100)
        let w2 = powerWindow(2, x: 200)
        let w3 = powerWindow(3, x: 300)
        let commands = [
            ApplyCommand(window: w1, frame: Rect(x: 5000, y: 0, width: 800, height: 600), preservesSize: true),
            ApplyCommand(window: w2, frame: Rect(x: 0, y: 0, width: 800, height: 600), preservesSize: false),
            ApplyCommand(window: w3, frame: Rect(x: 5000, y: 0, width: 800, height: 600), preservesSize: true),
        ]
        let ordered = FrameTransitionRuntime.prioritizeIncomingBeforeHiding(commands)
        #expect(ordered.map(\.window.id) == [w2.id, w1.id, w3.id])
    }

    @Test
    @MainActor
    func switcherCommandEscapeConsumesKeyAndCancelsWithoutSwitchingWindow() {
        #expect(WindowSwitcherHotkeyRegistry.shouldConsumeEscape(keyCode: 53, escapeHeld: true))
        #expect(!WindowSwitcherHotkeyRegistry.shouldConsumeEscape(keyCode: 53, escapeHeld: false))
        #expect(!WindowSwitcherHotkeyRegistry.shouldConsumeEscape(keyCode: 48, escapeHeld: true))

        let cmdVariants = WindowSwitcherHotkeyRegistry.escapeCarbonModifierVariants(for: [.command])
        #expect(cmdVariants.contains(0))
        #expect(cmdVariants.contains(WindowSwitcherHotkey.carbonModifiers([.command])))
        #expect(cmdVariants.contains(WindowSwitcherHotkey.carbonModifiers([.command, .shift])))

        // Session ouverte en maintenant Cmd : handleEscape() ferme sans activer aucune fenêtre.
        final class FocusCountingWriter: WindowFrameWriting, @unchecked Sendable {
            let focusCalls = OSAllocatedUnfairLock(initialState: 0)
            func setFrame(_ frame: CGRect, of window: WindowSnapshot) -> CGRect? { frame }
            func setFrames(_ updates: [WindowFrameUpdate]) -> [WindowID: CGRect?] { [:] }
            func readFrame(of window: WindowSnapshot) -> CGRect? { window.frame.cgRect }
            func focus(_ window: WindowSnapshot) -> Bool {
                focusCalls.withLock { $0 += 1 }
                return true
            }
        }
        let writer = FocusCountingWriter()
        let service = SnapshotService(
            provider: PowerUserProvider(windows: [powerWindow(1, x: 0), powerWindow(2, x: 500)]),
            frameWriter: writer,
            config: RoadieConfig(),
            intentStore: LayoutIntentStore(path: tempPath("177-esc-intents")),
            stageStore: StageStore(path: tempPath("177-esc-stages")),
            events: EventLog(path: tempPath("177-esc-events")),
            persistStateChanges: false
        )
        let controller = WindowSwitcherController(service: service)
        controller.cycle(profileID: nil, backwards: false, hold: "cmd")
        controller.handleEscape()
        // Aucun changement de fenêtre après annulation, même si accept() est invoqué ensuite.
        controller.accept()
        #expect(writer.focusCalls.withLock { $0 } == 0)
    }
}
