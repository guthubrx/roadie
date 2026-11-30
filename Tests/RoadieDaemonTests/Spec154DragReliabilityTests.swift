import AppKit
import RoadieAX
import Testing
import RoadieCore
@testable import RoadieDaemon

@Suite(.serialized) @MainActor struct Spec154DragReliabilityTests {
    @Test func anExistingRoadieZoomDoesNotCancelTheDrag() async throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        f.live.invalidate()
        f.service.effectiveIntentStore.save(LayoutIntent(scope: f.scope, windowIDs: [f.source],
            placements: [f.source: Rect(f.original(f.source))], source: .command, zoomedWindowID: f.source))
        f.live.begin(f.context, sourceGestureOwned: true, sourceWindowID: f.source, keepSourceAtOrigin: true)
        f.live.update(nil) // Le pointeur quitte sa feuille avant d'atteindre l'autre écran.
        #expect(f.live.isActive)
        var committed = false
        f.live.update(f.candidate())
        f.live.finish { committed = true }
        #expect(await f.waitFor { committed })
    }

    @Test func aZoomCommandDuringTheDragStillCancelsItsDrop() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        f.live.begin(f.context, sourceGestureOwned: true, sourceWindowID: f.source)
        f.service.effectiveIntentStore.save(LayoutIntent(scope: f.scope, windowIDs: [f.source],
            placements: [f.source: f.target], source: .command, zoomedWindowID: f.source))
        f.live.update(f.candidate())
        var committed = false
        f.live.finish { committed = true }
        #expect(!f.live.isActive && !committed)
    }
    @Test func aDuplicatedAppKitPressIsIgnoredButTheNextClickAtTheSamePointIsAccepted() {
        let rail = RailController()
        #expect(rail.acceptMouseDown(timestamp: 100, at: .zero))
        #expect(!rail.acceptMouseDown(timestamp: 100, at: .zero))
        #expect(rail.acceptMouseDown(timestamp: 100.01, at: .zero))
        #expect(rail.acceptMouseDown(timestamp: 100.01, at: CGPoint(x: 10, y: 20)))
        #expect(rail.acceptMouseDown(timestamp: 0, at: .zero))
        #expect(rail.acceptMouseDown(timestamp: 0, at: .zero))
    }

    @Test func cancellingAnInitiallyZoomedDragRestoresItsFramesAndIntent() async throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        f.live.invalidate()
        let intent = LayoutIntent(scope: f.scope, windowIDs: [f.source],
            placements: [f.source: Rect(f.original(f.source))], source: .command, zoomedWindowID: f.source)
        f.service.effectiveIntentStore.save(intent)
        f.live.begin(f.context, sourceGestureOwned: true, sourceWindowID: f.source, keepSourceAtOrigin: true)
        f.live.update(f.candidate())
        #expect(await f.waitFor { f.backend.frame(f.neighbor) == f.target.cgRect })
        f.live.finish()
        #expect(await f.waitFor { !f.live.isActive })
        #expect(f.backend.frame(f.neighbor) == f.original(f.neighbor))
        #expect(f.service.effectiveIntentStore.intent(for: f.scope) == intent)
    }

    @Test func replacingTheZoomWithAnotherZoomDuringTheDragRejectsTheDrop() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        f.live.invalidate()
        f.service.effectiveIntentStore.save(LayoutIntent(scope: f.scope, windowIDs: [f.source],
            placements: [f.source: f.target], source: .command, zoomedWindowID: f.source))
        f.live.begin(f.context, sourceGestureOwned: true, sourceWindowID: f.source)
        f.service.effectiveIntentStore.save(LayoutIntent(scope: f.scope, windowIDs: [f.neighbor],
            placements: [f.neighbor: f.target], source: .command, zoomedWindowID: f.neighbor))
        f.live.update(f.candidate())
        var committed = false
        f.live.finish { committed = true }
        #expect(!f.live.isActive && !committed)
    }

    @Test func updatingFramesOfTheSameZoomDoesNotRejectTheDrop() async throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        f.live.invalidate()
        var zoom = LayoutIntent(scope: f.scope, windowIDs: [f.source],
            placements: [f.source: Rect(f.original(f.source))], source: .command, zoomedWindowID: f.source)
        f.service.effectiveIntentStore.save(zoom)
        f.live.begin(f.context, sourceGestureOwned: true, sourceWindowID: f.source)
        zoom.placements[f.source] = f.target
        zoom.createdAt = Date()
        f.service.effectiveIntentStore.save(zoom)
        f.live.update(f.candidate())
        var committed = false
        f.live.finish { committed = true }
        #expect(await f.waitFor { committed })
    }

    @Test func removingTheZoomDuringTheDragRejectsTheDrop() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        f.live.invalidate()
        f.service.effectiveIntentStore.save(LayoutIntent(scope: f.scope, windowIDs: [f.source],
            placements: [f.source: f.target], source: .command, zoomedWindowID: f.source))
        f.live.begin(f.context, sourceGestureOwned: true, sourceWindowID: f.source)
        f.service.effectiveIntentStore.remove(scope: f.scope)
        f.live.update(f.candidate())
        var committed = false
        f.live.finish { committed = true }
        #expect(!f.live.isActive && !committed)
    }

    @Test func aNonZoomIntentUpdateDoesNotCancelTheDrag() async throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        f.live.begin(f.context, sourceGestureOwned: true, sourceWindowID: f.source)
        f.service.effectiveIntentStore.save(LayoutIntent(scope: f.scope, windowIDs: [f.source],
            placements: [f.source: f.target], source: .command))
        f.live.update(f.candidate())
        var committed = false
        f.live.finish { committed = true }
        #expect(await f.waitFor { committed })
    }

}

@Suite @MainActor struct Spec154PointerOcclusionTests {
    @Test func notificationCenterBackdropDoesNotBlockTitleOrResize() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        var snapshot = f.context.snapshot, backdrop = snapshot.windows[0]
        backdrop.window.id = WindowID(rawValue: 999)
        backdrop.window.bundleID = "com.apple.notificationcenterui"
        backdrop.window.frame = snapshot.displays[0].frame
        backdrop.window.isTileCandidate = false; backdrop.window.subrole = nil; backdrop.scope = nil
        snapshot.windows.insert(backdrop, at: 0)
        let frame = f.original(f.source), point = CGPoint(x: frame.midX, y: frame.minY + 12)
        #expect(WindowDragReorderController.dragSourceWindow(atAXPoint: point, in: snapshot)?.window.id == f.source)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: point, in: snapshot)?.window.id == f.source)
        #expect(FocusFollowsMousePicker.targetWindow(at: point, in: snapshot)?.window.id == f.source)
    }

    @Test(arguments: [false, true]) func aRealNotificationPanelStillBlocksTheWindowBehindIt(identified: Bool) throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        var snapshot = f.context.snapshot, panel = snapshot.windows[0]
        let frame = f.original(f.source), point = CGPoint(x: frame.midX, y: frame.minY + 12)
        panel.window.id = WindowID(rawValue: 999); panel.window.bundleID = "com.apple.notificationcenterui"
        panel.window.frame = Rect(CGRect(x: point.x - 50, y: point.y - 10, width: 100, height: 100))
        panel.window.isTileCandidate = false; panel.window.subrole = identified ? "AXSystemDialog" : nil; panel.scope = nil
        if identified { panel.window.frame = snapshot.displays[0].frame }
        snapshot.windows.insert(panel, at: 0)
        #expect(WindowDragReorderController.dragSourceWindow(atAXPoint: point, in: snapshot) == nil)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: point, in: snapshot) == nil)
        #expect(FocusFollowsMousePicker.targetWindow(at: point, in: snapshot) == nil)
    }

    @Test func screenSharingIndicatorOverlayDoesNotBlockResizeOrDrag() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        var snapshot = f.context.snapshot
        let sharingBorder = ScopedWindowSnapshot(
            window: WindowSnapshot(
                id: WindowID(rawValue: 8170),
                pid: 9999,
                appName: "Microsoft Teams ModuleHost",
                bundleID: "com.microsoft.teams2.modulehost",
                title: "Sharing Indicator",
                frame: snapshot.displays[0].frame,
                isOnScreen: true,
                isTileCandidate: false,
                subrole: nil,
                role: nil,
                furniture: nil
            ),
            scope: nil
        )
        snapshot.windows.insert(sharingBorder, at: 0)
        let frame = f.original(f.source)
        let titlePoint = CGPoint(x: frame.midX, y: frame.minY + 12)
        let edgePoint = CGPoint(x: frame.maxX - 1, y: frame.midY)
        #expect(WindowDragReorderController.dragSourceWindow(atAXPoint: titlePoint, in: snapshot)?.window.id == f.source)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: edgePoint, in: snapshot)?.window.id == f.source)
        #expect(FocusFollowsMousePicker.targetWindow(at: titlePoint, in: snapshot)?.window.id == f.source)

        // Une vraie barre de contrôle flottante (cadre partiel) reste bloquante sous le curseur.
        let controlBar = ScopedWindowSnapshot(
            window: WindowSnapshot(
                id: WindowID(rawValue: 8165),
                pid: 9998,
                appName: "Microsoft Teams",
                bundleID: "com.microsoft.teams2",
                title: "Sharing control bar",
                frame: Rect(CGRect(x: titlePoint.x - 160, y: titlePoint.y - 10, width: 327, height: 39)),
                isOnScreen: true,
                isTileCandidate: false,
                subrole: nil,
                role: nil,
                furniture: nil
            ),
            scope: nil
        )
        snapshot.windows.insert(controlBar, at: 0)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: titlePoint, in: snapshot) == nil)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: edgePoint, in: snapshot)?.window.id == f.source)
    }

    @Test func windowServerCursorAtClickPointDoesNotBlockResizeOrDrag() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        var snapshot = f.context.snapshot
        let frame = f.original(f.source)
        let edgePoint = CGPoint(x: frame.midX, y: frame.maxY - 1)
        let cursor = ScopedWindowSnapshot(
            window: WindowSnapshot(
                id: WindowID(rawValue: 3),
                pid: 150,
                appName: "Window Server",
                bundleID: "",
                title: "Cursor",
                frame: Rect(CGRect(x: edgePoint.x - 10, y: edgePoint.y - 10, width: 28, height: 40)),
                isOnScreen: true,
                isTileCandidate: false,
                subrole: nil,
                role: nil,
                furniture: nil
            ),
            scope: nil
        )
        snapshot.windows.insert(cursor, at: 0)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: edgePoint, in: snapshot)?.window.id == f.source)
        #expect(FocusFollowsMousePicker.targetWindow(at: edgePoint, in: snapshot)?.window.id == f.source)
        #expect(ModifierWindowRuntime.target(at: edgePoint, snapshot: snapshot)?.window.id == f.source)
    }

    @Test func genericHighLayerNegativeLayerAndTransparentOverlaysDoNotBlockPointer() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        var snapshot = f.context.snapshot
        let frame = f.original(f.source)
        let edgePoint = CGPoint(x: frame.maxX - 1, y: frame.midY)
        let partialBox = Rect(CGRect(x: edgePoint.x - 100, y: edgePoint.y - 100, width: 300, height: 300))

        // Overlay arbitraire inconnu à couche extrême (>= 1000), transparent (alpha 0) et sous-bureau (layer < 0).
        let highLayerHUD = ScopedWindowSnapshot(
            window: WindowSnapshot(
                id: WindowID(rawValue: 9001),
                pid: 4201,
                appName: "Unknown Recorder",
                bundleID: "com.unknown.recorder",
                title: "Border Overlay",
                frame: partialBox,
                isOnScreen: true,
                isTileCandidate: false,
                subrole: nil,
                role: nil,
                furniture: nil,
                cgLayer: 1000,
                cgAlpha: 1.0
            ),
            scope: nil
        )
        let invisibleGlass = ScopedWindowSnapshot(
            window: WindowSnapshot(
                id: WindowID(rawValue: 9002),
                pid: 4202,
                appName: "Invisible Layer",
                bundleID: "com.unknown.glass",
                title: "Glass",
                frame: partialBox,
                isOnScreen: true,
                isTileCandidate: false,
                subrole: nil,
                role: nil,
                furniture: nil,
                cgLayer: 0,
                cgAlpha: 0.0
            ),
            scope: nil
        )
        let belowDesktop = ScopedWindowSnapshot(
            window: WindowSnapshot(
                id: WindowID(rawValue: 9003),
                pid: 4203,
                appName: "Wallpaper Helper",
                bundleID: "com.unknown.wallpaper",
                title: "Backdrop",
                frame: partialBox,
                isOnScreen: true,
                isTileCandidate: false,
                subrole: nil,
                role: nil,
                furniture: nil,
                cgLayer: -10,
                cgAlpha: 1.0
            ),
            scope: nil
        )
        snapshot.windows.insert(contentsOf: [highLayerHUD, invisibleGlass, belowDesktop], at: 0)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: edgePoint, in: snapshot)?.window.id == f.source)
        #expect(FocusFollowsMousePicker.targetWindow(at: edgePoint, in: snapshot)?.window.id == f.source)
        #expect(ModifierWindowRuntime.target(at: edgePoint, snapshot: snapshot)?.window.id == f.source)

        // Une vraie barre flottante interactive à couche basse (layer 19, opaque, cadre partiel) reste bloquante.
        let interactiveBar = ScopedWindowSnapshot(
            window: WindowSnapshot(
                id: WindowID(rawValue: 9004),
                pid: 4204,
                appName: "Floating Controls",
                bundleID: "com.unknown.controls",
                title: "Control Bar",
                frame: Rect(CGRect(x: edgePoint.x - 160, y: edgePoint.y - 20, width: 327, height: 39)),
                isOnScreen: true,
                isTileCandidate: false,
                subrole: nil,
                role: nil,
                furniture: nil,
                cgLayer: 19,
                cgAlpha: 1.0
            ),
            scope: nil
        )
        snapshot.windows.insert(interactiveBar, at: 0)
        #expect(FocusFollowsMousePicker.gestureTargetWindow(at: edgePoint, in: snapshot) == nil)

        // Rétrocompatibilité JSON : un snapshot historique sans cgLayer/cgAlpha décode sur 0 et 1.0.
        let legacyJSON = """
        {"id":42,"pid":100,"appName":"Test","bundleID":"com.test","title":"T","frame":{"x":0,"y":0,"width":100,"height":100},"isOnScreen":true,"isTileCandidate":true}
        """
        let decoded = try JSONDecoder().decode(WindowSnapshot.self, from: Data(legacyJSON.utf8))
        #expect(decoded.cgLayer == 0)
        #expect(decoded.cgAlpha == 1.0)
    }

    @Test func lotLDropPreviewMakeContextReusesCachedGestureSnapshotWhenAvailable() throws {
        let f = try Drag143Fixture(); defer { f.clean() }
        // Préchauffer le cache valide via un relevé partagé.
        let initial = f.service.sharedSnapshot()
        let engine = DropPreviewEngine(service: f.service)
        #expect(f.service.validCachedSnapshot(followFocus: false) != nil)
        let cachedContext = engine.makeContext(preferCachedSnapshot: true)
        #expect(cachedContext.snapshot.displays == initial.displays)
        #expect(cachedContext.snapshot.windows.map(\.window.id) == initial.windows.map(\.window.id))

        // Après un changement d'observation (`noteObservationChange`), même immédiatement dans `maxAge`,
        // `validCachedSnapshot` est refusé et `makeContext(preferCachedSnapshot: true)` relit un relevé frais
        // qui reflète le nouveau cadre (sans reprendre l'ancien relevé via `sharedSnapshot()`).
        let sourceWindow = try #require(initial.windows.first { $0.window.id == f.source }?.window)
        let moved = CGRect(x: 120, y: 80, width: 420, height: 360)
        _ = f.backend.setFrame(moved, of: sourceWindow)
        f.service.noteObservationChange()
        #expect(f.service.validCachedSnapshot(followFocus: false) == nil)
        let afterObservationChange = engine.makeContext(preferCachedSnapshot: true)
        #expect(afterObservationChange.snapshot.windows.first { $0.window.id == f.source }?.window.frame.cgRect == moved)
        #expect(f.service.validCachedSnapshot(followFocus: false) != nil)

        // Après invalidation explicite, le cache n'est plus réutilisé et `makeContext` retombe sur un relevé frais.
        f.service.invalidateSharedSnapshot()
        #expect(f.service.validCachedSnapshot(followFocus: false) == nil)
        let refreshedContext = engine.makeContext(preferCachedSnapshot: true)
        #expect(refreshedContext.snapshot.displays == initial.displays)
    }
}

@Suite(.serialized) @MainActor struct Spec154ModifierDisplayTests {
    @Test(arguments: [false, true]) func focusMetadataDoesNotCancelButGeometryChangesDo(geometryChanged: Bool) throws {
        let f = try Drag143Fixture(); defer { f.clean() }; f.live.invalidate()
        let latest = f.service.sharedSnapshot()
        var press = latest
        if geometryChanged { press.displays[0].frame.x += 10 }
        else { press.displays[0].isMain.toggle() }
        let source = try #require(press.windows.first { $0.window.id == f.source })
        let point = CGPoint(x: source.window.frame.x + 50, y: source.window.frame.y + 50)
        let runtime = ModifierWindowRuntime(service: f.service, input: UserInputActivity(), automaticCadence: false)
        defer { runtime.cancelImmediately(reason: "test") }
        #expect(runtime.begin(source: source, snapshot: press, at: point, operation: .resize))
        runtime.flush()
        #expect(runtime.isActive == !geometryChanged)
    }
}
