import Foundation
import Testing
import RoadieAX
import RoadieCore
@testable import RoadieDaemon

@Suite
struct Spec172SilentPlacementAndQueryTests {
    private let display1 = DisplaySnapshot(
        id: DisplayID(rawValue: "display-builtin-uuid"),
        index: 1,
        name: "Built-in Retina Display",
        frame: Rect(x: 0, y: 0, width: 1728, height: 1117),
        visibleFrame: Rect(x: 0, y: 25, width: 1728, height: 1092),
        isMain: true
    )
    private let display2 = DisplaySnapshot(
        id: DisplayID(rawValue: "display-lg-uuid"),
        index: 2,
        name: "LG HDR 4K",
        frame: Rect(x: 1728, y: 0, width: 2560, height: 1440),
        visibleFrame: Rect(x: 1728, y: 25, width: 2560, height: 1415),
        isMain: false
    )

    private func makeWindow(
        _ id: UInt32,
        app: String = "Google Chrome",
        bundleID: String = "com.google.Chrome",
        title: String = "Revue Visual Test",
        pid: Int32 = 4242,
        x: Double = 1800,
        y: Double = 100
    ) -> WindowSnapshot {
        WindowSnapshot(
            id: WindowID(rawValue: id),
            pid: pid,
            appName: app,
            bundleID: bundleID,
            title: title,
            frame: Rect(x: x, y: y, width: 1200, height: 800),
            isOnScreen: true,
            isTileCandidate: true
        )
    }

    @Test
    func queryStageSnapshotsExposeRailPositionAndIsActivePerDisplay() throws {
        let store = StageStore(path: tempPath("spec172-query-stages"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let d1Stage8Win = makeWindow(101, app: "Notes", bundleID: "com.apple.Notes", title: "Work", x: 100)
        let d1Stage1Win = makeWindow(102, app: "Finder", bundleID: "com.apple.finder", title: "Docs", x: 120)
        let d2Stage3Win = makeWindow(201, app: "Terminal", bundleID: "com.apple.Terminal", title: "Code", x: 1850)

        // Sur l'écran 1, la stage nommée "Work" (id=8) est en position 1 du rail (inactive),
        // et la stage id=1 est en position 2 (active). Sur l'écran 2, stage id=3 est active.
        let scope1 = PersistentStageScope(
            displayID: display1.id,
            activeStageID: StageID(rawValue: "1"),
            stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", members: [
                    PersistentStageMember(windowID: d1Stage8Win.id, bundleID: d1Stage8Win.bundleID, title: d1Stage8Win.title, frame: d1Stage8Win.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", members: [
                    PersistentStageMember(windowID: d1Stage1Win.id, bundleID: d1Stage1Win.bundleID, title: d1Stage1Win.title, frame: d1Stage1Win.frame)
                ])
            ]
        )
        let scope2 = PersistentStageScope(
            displayID: display2.id,
            activeStageID: StageID(rawValue: "3"),
            stages: [
                PersistentStage(id: StageID(rawValue: "3"), name: "Dev", members: [
                    PersistentStageMember(windowID: d2Stage3Win.id, bundleID: d2Stage3Win.bundleID, title: d2Stage3Win.title, frame: d2Stage3Win.frame)
                ])
            ]
        )
        store.save(PersistentStageState(scopes: [scope1, scope2], activeDisplayID: display2.id))

        let provider = PowerUserProvider(displays: [display1, display2], windows: [d1Stage8Win, d1Stage1Win, d2Stage3Win])
        provider.focusedID = d2Stage3Win.id
        let service = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let daemonSnapshot = service.snapshot(followFocus: false)

        let automation = AutomationSnapshotService(stageStore: store).snapshot(from: daemonSnapshot)
        let d1Stages = automation.stages.filter { $0.displayId == display1.id.rawValue }
        #expect(d1Stages.map(\.id) == ["8", "1"])
        #expect(d1Stages.map(\.position) == [1, 2])
        #expect(d1Stages.map(\.isActive) == [false, true])

        let d2Stages = automation.stages.filter { $0.displayId == display2.id.rawValue }
        let d2Stage3 = try #require(d2Stages.first { $0.id == "3" })
        #expect(d2Stage3.position == 1)
        #expect(d2Stage3.isActive == true)
        #expect(d2Stages.filter { $0.id != "3" }.allSatisfy { !$0.isActive })

        // Rétrocompatibilité JSON : un snapshot hérité sans position/isActive décode sans erreur.
        let legacyJSON = """
        {"id":"stage-old","desktopId":"desktop-1","displayId":"display-1","name":"Old","mode":"bsp","windowIds":[]}
        """.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(AutomationStageSnapshot.self, from: legacyJSON)
        #expect(decodedLegacy.position == nil)
        #expect(decodedLegacy.isActive == false)
    }

    @Test
    func stageAssignWithExplicitWindowDisplayAndNoFollowDoesNotSwitchActiveStages() throws {
        let store = StageStore(path: tempPath("spec172-stage-assign-silent"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let d1InactiveWin = makeWindow(101, app: "Notes", bundleID: "com.apple.Notes", title: "Bg", x: 100)
        let d1ActiveWin = makeWindow(102, app: "Mail", bundleID: "com.apple.mail", title: "Inbox", x: 120)
        let d2UserWin = makeWindow(201, app: "Terminal", bundleID: "com.apple.Terminal", title: "Work", x: 1850)
        let chromeWin = makeWindow(202, app: "Google Chrome", bundleID: "com.google.Chrome", title: "Playwright", x: 1900)

        let scope1 = PersistentStageScope(
            displayID: display1.id,
            activeStageID: StageID(rawValue: "1"),
            stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", members: [
                    PersistentStageMember(windowID: d1InactiveWin.id, bundleID: d1InactiveWin.bundleID, title: d1InactiveWin.title, frame: d1InactiveWin.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", members: [
                    PersistentStageMember(windowID: d1ActiveWin.id, bundleID: d1ActiveWin.bundleID, title: d1ActiveWin.title, frame: d1ActiveWin.frame)
                ])
            ]
        )
        let scope2 = PersistentStageScope(
            displayID: display2.id,
            activeStageID: StageID(rawValue: "2"),
            stages: [
                PersistentStage(id: StageID(rawValue: "2"), name: "Main", focusedWindowID: d2UserWin.id, members: [
                    PersistentStageMember(windowID: d2UserWin.id, bundleID: d2UserWin.bundleID, title: d2UserWin.title, frame: d2UserWin.frame),
                    PersistentStageMember(windowID: chromeWin.id, bundleID: chromeWin.bundleID, title: chromeWin.title, frame: chromeWin.frame)
                ])
            ]
        )
        store.save(PersistentStageState(scopes: [scope1, scope2], activeDisplayID: display2.id))

        let provider = PowerUserProvider(displays: [display1, display2], windows: [d1InactiveWin, d1ActiveWin, d2UserWin, chromeWin])
        provider.focusedID = d2UserWin.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)

        // Assigner Chrome (202) vers l'écran 1, stage id=8 (inactive) sans suivre.
        let result = StageCommandService(service: snapshots, store: store, config: RoadieConfig())
            .assign("8", windowID: chromeWin.id, displaySelector: "1", follow: false)
        #expect(result.changed)
        #expect(result.outcome != .failed)

        let postState = store.state()
        let postScope1 = try #require(postState.scopes.first { $0.displayID == display1.id })
        let postScope2 = try #require(postState.scopes.first { $0.displayID == display2.id })

        // La fenêtre Chrome est dans la stage 8 de l'écran 1, SANS création de stage 8 sur l'écran 2,
        // et SANS basculer la stage active de l'écran 1 ni de l'écran 2.
        #expect(postScope1.stages.first { $0.id == StageID(rawValue: "8") }?.members.contains { $0.windowID == chromeWin.id } == true)
        #expect(postScope1.activeStageID == StageID(rawValue: "1"))
        #expect(postScope2.activeStageID == StageID(rawValue: "2"))
        #expect(!postScope2.stages.contains { $0.id == StageID(rawValue: "8") })
        #expect(postState.activeDisplayID == display2.id)
        #expect(provider.focusedID == d2UserWin.id)
    }

    @Test
    func stageAssignPositionTargetsExplicitDisplayByRailPositionSilently() throws {
        let store = StageStore(path: tempPath("spec172-stage-assign-pos-silent"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let d1Pos1Win = makeWindow(101, app: "Notes", bundleID: "com.apple.Notes", title: "Slot1", x: 100)
        let d1Pos2Win = makeWindow(102, app: "Mail", bundleID: "com.apple.mail", title: "Slot2", x: 120)
        let d2Chrome = makeWindow(202, app: "Google Chrome", bundleID: "com.google.Chrome", title: "Test", x: 1900)

        let scope1 = PersistentStageScope(
            displayID: display1.id,
            activeStageID: StageID(rawValue: "1"),
            stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Tests", members: [
                    PersistentStageMember(windowID: d1Pos1Win.id, bundleID: d1Pos1Win.bundleID, title: d1Pos1Win.title, frame: d1Pos1Win.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", members: [
                    PersistentStageMember(windowID: d1Pos2Win.id, bundleID: d1Pos2Win.bundleID, title: d1Pos2Win.title, frame: d1Pos2Win.frame)
                ])
            ]
        )
        let scope2 = PersistentStageScope(
            displayID: display2.id,
            activeStageID: StageID(rawValue: "2"),
            stages: [
                PersistentStage(id: StageID(rawValue: "2"), name: "Main", members: [
                    PersistentStageMember(windowID: d2Chrome.id, bundleID: d2Chrome.bundleID, title: d2Chrome.title, frame: d2Chrome.frame)
                ])
            ]
        )
        store.save(PersistentStageState(scopes: [scope1, scope2], activeDisplayID: display2.id))

        let provider = PowerUserProvider(displays: [display1, display2], windows: [d1Pos1Win, d1Pos2Win, d2Chrome])
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)

        // Position 1 sur "Built-in Retina Display" résout vers la stage id=8 ("Tests").
        let result = StageCommandService(service: snapshots, store: store, config: RoadieConfig())
            .assignPosition(1, windowID: d2Chrome.id, displaySelector: "Built-in Retina Display", follow: false)
        #expect(result.changed)
        let postScope1 = try #require(store.state().scopes.first { $0.displayID == display1.id })
        #expect(postScope1.stages.first { $0.id == StageID(rawValue: "8") }?.members.contains { $0.windowID == d2Chrome.id } == true)
        #expect(postScope1.activeStageID == StageID(rawValue: "1"))
    }

    @Test
    func windowDisplayWithExplicitWindowAndNoFollowTransfersCleanly() throws {
        let store = StageStore(path: tempPath("spec172-window-display"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let d2User = makeWindow(201, app: "Terminal", bundleID: "com.apple.Terminal", title: "Shell", x: 1850)
        let d2Chrome = makeWindow(202, app: "Google Chrome", bundleID: "com.google.Chrome", title: "Fresh", x: 1900)

        let scope1 = PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "1"), stages: [
            PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", members: [])
        ])
        let scope2 = PersistentStageScope(displayID: display2.id, activeStageID: StageID(rawValue: "1"), stages: [
            PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", focusedWindowID: d2User.id, members: [
                PersistentStageMember(windowID: d2User.id, bundleID: d2User.bundleID, title: d2User.title, frame: d2User.frame),
                PersistentStageMember(windowID: d2Chrome.id, bundleID: d2Chrome.bundleID, title: d2Chrome.title, frame: d2Chrome.frame)
            ])
        ])
        store.save(PersistentStageState(scopes: [scope1, scope2], activeDisplayID: display2.id))

        let provider = PowerUserProvider(displays: [display1, display2], windows: [d2User, d2Chrome])
        provider.focusedID = d2User.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)

        let result = WindowCommandService(service: snapshots)
            .sendToDisplay("display-builtin-uuid", windowID: d2Chrome.id, follow: false)
        #expect(result.changed)
        #expect(result.outcome != .failed)

        let postState = store.state()
        let postScope1 = try #require(postState.scopes.first { $0.displayID == display1.id })
        #expect(postScope1.stages.first { $0.id == StageID(rawValue: "1") }?.members.contains { $0.windowID == d2Chrome.id } == true)
        #expect(postState.activeDisplayID == display2.id)
        #expect(provider.focusedID == d2User.id)
    }

    @Test
    func oneShotRulePlacesNewWindowIntoInactiveStageSilentlyAndConsumesOnce() throws {
        let store = StageStore(path: tempPath("spec172-oneshot-maintainer"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let d1InactiveWin = makeWindow(172101, app: "Notes", bundleID: "com.apple.Notes", title: "Slot1", x: 100)
        let d1ActiveWin = makeWindow(172102, app: "Mail", bundleID: "com.apple.mail", title: "Slot2", x: 120)
        let d2UserWin = makeWindow(172201, app: "Terminal", bundleID: "com.apple.Terminal", title: "Editor", x: 1850)
        let newChrome = makeWindow(172303, app: "Google Chrome", bundleID: "com.google.Chrome", title: "Revue E2E - Page", pid: 9090, x: 1900)

        let scope1 = PersistentStageScope(
            displayID: display1.id,
            activeStageID: StageID(rawValue: "1"),
            stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Tests", members: [
                    PersistentStageMember(windowID: d1InactiveWin.id, bundleID: d1InactiveWin.bundleID, title: d1InactiveWin.title, frame: d1InactiveWin.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", members: [
                    PersistentStageMember(windowID: d1ActiveWin.id, bundleID: d1ActiveWin.bundleID, title: d1ActiveWin.title, frame: d1ActiveWin.frame)
                ])
            ]
        )
        let scope2 = PersistentStageScope(
            displayID: display2.id,
            activeStageID: StageID(rawValue: "2"),
            stages: [
                PersistentStage(id: StageID(rawValue: "2"), name: "Main", focusedWindowID: d2UserWin.id, members: [
                    PersistentStageMember(windowID: d2UserWin.id, bundleID: d2UserWin.bundleID, title: d2UserWin.title, frame: d2UserWin.frame)
                ])
            ]
        )
        store.save(PersistentStageState(scopes: [scope1, scope2], activeDisplayID: display2.id))

        let oneShotStore = OneShotWindowRulesStore()
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let rule = OneShotWindowRule(
            app: "Google Chrome",
            titlePrefix: "Revue E2E",
            display: "1",
            stagePosition: 1,
            follow: false,
            createdAt: t0,
            ttlSeconds: 30
        )
        #expect(oneShotStore.add(rule, now: t0))

        // Chrome vient tout juste de s'ouvrir sur l'écran 2 et de prendre le focus macOS.
        let provider = PowerUserProvider(displays: [display1, display2], windows: [d1InactiveWin, d1ActiveWin, d2UserWin, newChrome])
        provider.focusedID = newChrome.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let events = EventLog()
        let maintainer = LayoutMaintainer(
            service: snapshots,
            events: events,
            ruleEngine: nil, // Même sans aucune règle permanente dans roadies.toml !
            store: store,
            oneShotRules: oneShotStore,
            now: { t0.addingTimeInterval(1) }
        )

        _ = maintainer.tick(cause: "ax:created")

        // 1. La règle ponctuelle a été consommée (single-shot).
        #expect(oneShotStore.list(now: t0.addingTimeInterval(2)).isEmpty)

        // 2. Chrome a été rangé dans la stage 8 (position 1 de l'écran 1), qui reste INACTIVE.
        let postState = store.state()
        let postScope1 = try #require(postState.scopes.first { $0.displayID == display1.id })
        #expect(postScope1.stages.first { $0.id == StageID(rawValue: "8") }?.members.contains { $0.windowID == newChrome.id } == true)
        #expect(postScope1.activeStageID == StageID(rawValue: "1"))

        // 3. L'écran 2 reste actif et le focus a été rendu à la fenêtre précédente de François (d2UserWin).
        #expect(postState.activeDisplayID == display2.id)
        #expect(provider.focusedID == d2UserWin.id)
    }

    @Test
    @MainActor
    func cliRouterHandlesAddOnceListOnceClearOnceAndNewStageWindowFlags() throws {
        let store = StageStore(path: tempPath("spec172-cli-router"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let d1Win = makeWindow(101, app: "Notes", bundleID: "com.apple.Notes", title: "Slot1", x: 100)
        let d2Win = makeWindow(201, app: "Terminal", bundleID: "com.apple.Terminal", title: "Work", x: 1850)
        let d2Chrome = makeWindow(202, app: "Google Chrome", bundleID: "com.google.Chrome", title: "Playwright", x: 1900)
        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "1"), stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Tests", members: [
                    PersistentStageMember(windowID: d1Win.id, bundleID: d1Win.bundleID, title: d1Win.title, frame: d1Win.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", members: [])
            ]),
            PersistentStageScope(displayID: display2.id, activeStageID: StageID(rawValue: "2"), stages: [
                PersistentStage(id: StageID(rawValue: "2"), name: "Main", focusedWindowID: d2Win.id, members: [
                    PersistentStageMember(windowID: d2Win.id, bundleID: d2Win.bundleID, title: d2Win.title, frame: d2Win.frame),
                    PersistentStageMember(windowID: d2Chrome.id, bundleID: d2Chrome.bundleID, title: d2Chrome.title, frame: d2Chrome.frame)
                ])
            ])
        ], activeDisplayID: display2.id))

        let provider = PowerUserProvider(displays: [display1, display2], windows: [d1Win, d2Win, d2Chrome])
        provider.focusedID = d2Win.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let oneShotStore = OneShotWindowRulesStore()
        let router = CLICommandRouter(makeService: { _ in snapshots }, oneShotRules: oneShotStore)

        // 1. rules add-once -> list-once -> clear-once
        let addResp = router.run([
            "rules", "add-once",
            "--app", "Google Chrome",
            "--display", "1",
            "--stage-position", "1",
            "--no-follow",
            "--ttl", "25",
            "--json"
        ])
        #expect(addResp.exitCode == 0)
        #expect(oneShotStore.list().count == 1)

        let listResp = router.run(["rules", "list-once", "--json"])
        #expect(listResp.exitCode == 0)
        #expect(listResp.stdout.contains("Google Chrome"))

        let clearResp = router.run(["rules", "clear-once"])
        #expect(clearResp.exitCode == 0)
        #expect(clearResp.stdout.contains("removed=1"))
        #expect(oneShotStore.list().isEmpty)

        // 2. stage assign --window 202 --display 1 --stage-position 1 --no-follow
        let assignResp = router.run([
            "stage", "assign",
            "--window", "202",
            "--display", "1",
            "--stage-position", "1",
            "--no-follow"
        ])
        #expect(assignResp.exitCode == 0)
        let postScope1 = try #require(store.state().scopes.first { $0.displayID == display1.id })
        #expect(postScope1.stages.first { $0.id == StageID(rawValue: "8") }?.members.contains { $0.windowID == d2Chrome.id } == true)
        #expect(postScope1.activeStageID == StageID(rawValue: "1"))

        // 3. window display 2 --window 202 --no-follow
        let winDispResp = router.run(["window", "display", "2", "--window", "202", "--no-follow"])
        #expect(winDispResp.exitCode == 0)

        // 4. Flags conflictuels rejetés avec code 64
        let conflictResp = router.run(["stage", "assign", "8", "--follow", "--no-follow"])
        #expect(conflictResp.exitCode == 64)
    }

    @Test
    func bundleIdentifierFallbackResolvesEnclosingAppBundleFromExecutablePath() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("spec172-bundle-fallback-\(UUID().uuidString)", isDirectory: true)
        let appURL = root.appendingPathComponent("Google Chrome.app", isDirectory: true)
        let contentsURL = appURL.appendingPathComponent("Contents", isDirectory: true)
        let macOSURL = contentsURL.appendingPathComponent("MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: macOSURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.google.Chrome",
            "CFBundleName": "Google Chrome",
            "CFBundleExecutable": "Google Chrome"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsURL.appendingPathComponent("Info.plist"))
        let execURL = macOSURL.appendingPathComponent("Google Chrome")
        try Data().write(to: execURL)

        let enclosing = LiveSystemSnapshotProvider.enclosingAppBundleURL(for: execURL)
        #expect(enclosing?.standardizedFileURL == appURL.standardizedFileURL)
        let resolved = enclosing.flatMap { LiveSystemSnapshotProvider.cachedBundleIdentifier(forAppURL: $0) }
        #expect(resolved == "com.google.Chrome")
    }

    @Test
    func oneShotNoFollowRestoresArmedFocusOnDisplay2EvenWhenHistoryHasDisplay1Window() throws {
        let store = StageStore(path: tempPath("spec172-oneshot-restore-exact"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let d1InactiveWin = makeWindow(101, app: "Notes", bundleID: "com.apple.Notes", title: "Work", x: 100)
        let d1TextEdit = makeWindow(377770, app: "TextEdit", bundleID: "com.apple.TextEdit", title: "Untitled", x: 120)
        let d2Firefox = makeWindow(377712, app: "Firefox", bundleID: "org.mozilla.firefox", title: "App", x: 1850)
        let newChrome = makeWindow(452870, app: "Google Chrome", bundleID: "com.google.Chrome", title: "about:blank", pid: 9091, x: 1900)

        let scope1 = PersistentStageScope(
            displayID: display1.id,
            activeStageID: StageID(rawValue: "1"),
            stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", members: [
                    PersistentStageMember(windowID: d1InactiveWin.id, bundleID: d1InactiveWin.bundleID, title: d1InactiveWin.title, frame: d1InactiveWin.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "1"), name: "Stage 1", focusedWindowID: d1TextEdit.id, members: [
                    PersistentStageMember(windowID: d1TextEdit.id, bundleID: d1TextEdit.bundleID, title: d1TextEdit.title, frame: d1TextEdit.frame)
                ])
            ]
        )
        let scope2 = PersistentStageScope(
            displayID: display2.id,
            activeStageID: StageID(rawValue: "2"),
            stages: [
                PersistentStage(id: StageID(rawValue: "2"), name: "Stage 2", focusedWindowID: d2Firefox.id, members: [
                    PersistentStageMember(windowID: d2Firefox.id, bundleID: d2Firefox.bundleID, title: d2Firefox.title, frame: d2Firefox.frame)
                ])
            ]
        )
        store.save(PersistentStageState(scopes: [scope1, scope2], activeDisplayID: display2.id))

        // Simuler un historique partagé pollué par TextEdit (écran 1) devant Firefox (écran 2).
        WindowSwitcherFocusHistory.shared.observe(d2Firefox.id)
        WindowSwitcherFocusHistory.shared.observe(d1TextEdit.id)

        let oneShotStore = OneShotWindowRulesStore()
        let t0 = Date(timeIntervalSince1970: 1_800_000_100)
        let rule = OneShotWindowRule(
            bundleID: "com.google.Chrome",
            display: "1",
            stagePosition: 1,
            follow: false,
            returnFocusWindowID: d2Firefox.id,
            returnDisplayID: display2.id.rawValue,
            createdAt: t0,
            ttlSeconds: 60
        )
        #expect(oneShotStore.add(rule, now: t0))

        let provider = PowerUserProvider(displays: [display1, display2], windows: [d1InactiveWin, d1TextEdit, d2Firefox, newChrome])
        provider.focusedID = newChrome.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let maintainer = LayoutMaintainer(
            service: snapshots,
            events: EventLog(),
            ruleEngine: nil,
            store: store,
            oneShotRules: oneShotStore,
            now: { t0.addingTimeInterval(1) }
        )

        _ = maintainer.tick(cause: "ax:didActivateApplication")

        let postState = store.state()
        let postScope1 = try #require(postState.scopes.first { $0.displayID == display1.id })
        #expect(postScope1.stages.first { $0.id == StageID(rawValue: "8") }?.members.contains { $0.windowID == newChrome.id } == true)
        #expect(postScope1.activeStageID == StageID(rawValue: "1"))
        #expect(postState.activeDisplayID == display2.id)
        // Le focus revient sur Firefox (377712, écran 2), JAMAIS sur TextEdit (377770, écran 1).
        #expect(provider.focusedID == d2Firefox.id)
    }

    @Test
    func deferredOneShotRuleNeverBlocksSubsequentMatchingRule() throws {
        let store = StageStore(path: tempPath("spec172-oneshot-no-hol-blocking"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let workWin = makeWindow(101, app: "T3 Code", bundleID: "com.t3tools.t3code", title: "Work", x: 100)
        let newChrome = makeWindow(305, app: "Google Chrome", bundleID: "com.google.Chrome", title: "about:blank", pid: 9101, x: 140)
        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "8"), stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", focusedWindowID: workWin.id, members: [
                    PersistentStageMember(windowID: workWin.id, bundleID: workWin.bundleID, title: workWin.title, frame: workWin.frame)
                ])
            ])
        ], activeDisplayID: display1.id))

        let oneShotStore = OneShotWindowRulesStore()
        let t0 = Date(timeIntervalSince1970: 1_800_000_200)
        // Règle 1 en tête de file visant un écran débranché -> renvoie `.deferred`.
        let deferredRule = OneShotWindowRule(
            id: "once-deferred",
            app: "Google Chrome",
            display: "DISCONNECTED-DISPLAY",
            stage: "7",
            follow: false,
            createdAt: t0,
            ttlSeconds: 120
        )
        // Règle 2 derrière visant la stage 4 sur l'écran courant -> doit s'appliquer sans être bloquée.
        let validRule = OneShotWindowRule(
            id: "once-valid-stage4",
            app: "Google Chrome",
            stage: "4",
            follow: false,
            returnFocusWindowID: workWin.id,
            returnDisplayID: display1.id.rawValue,
            createdAt: t0.addingTimeInterval(1),
            ttlSeconds: 120
        )
        #expect(oneShotStore.add(deferredRule, now: t0))
        #expect(oneShotStore.add(validRule, now: t0.addingTimeInterval(1)))

        let provider = PowerUserProvider(displays: [display1], windows: [workWin, newChrome])
        provider.focusedID = newChrome.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let maintainer = LayoutMaintainer(
            service: snapshots,
            events: EventLog(),
            ruleEngine: nil,
            store: store,
            oneShotRules: oneShotStore,
            now: { t0.addingTimeInterval(2) }
        )

        _ = maintainer.tick(cause: "ax:created")

        let postScope = try #require(store.state().scopes.first { $0.displayID == display1.id })
        #expect(postScope.stages.first { $0.id == StageID(rawValue: "4") }?.members.contains { $0.windowID == newChrome.id } == true)
        #expect(postScope.activeStageID == StageID(rawValue: "8"))
        #expect(provider.focusedID == workWin.id)
        // La règle valide a été consommée ; la règle différée reste en attente de son écran.
        #expect(oneShotStore.list(now: t0.addingTimeInterval(3)).map(\.id) == ["once-deferred"])
    }

    @Test
    func oneShotStagePositionBeyondVisibleCountCreatesDedicatedStageWithoutMixingDeadMembers() throws {
        let store = StageStore(path: tempPath("spec172-oneshot-stage-position-create"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let workWin = makeWindow(101, app: "T3 Code", bundleID: "com.t3tools.t3code", title: "Work", x: 100)
        let deadWin = makeWindow(199, app: "OldApp", bundleID: "com.old.app", title: "Closed", x: 100)
        let newChrome = makeWindow(306, app: "Google Chrome", bundleID: "com.google.Chrome", title: "about:blank", pid: 9102, x: 140)
        // Seule la stage 8 est visible ; la stage 3 contient un membre fermé (non vide, donc pas emptyStageID).
        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "8"), stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", focusedWindowID: workWin.id, members: [
                    PersistentStageMember(windowID: workWin.id, bundleID: workWin.bundleID, title: workWin.title, frame: workWin.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "3"), name: "Stage 3", members: [
                    PersistentStageMember(windowID: deadWin.id, bundleID: deadWin.bundleID, title: deadWin.title, frame: deadWin.frame)
                ])
            ])
        ], activeDisplayID: display1.id))

        let oneShotStore = OneShotWindowRulesStore()
        let t0 = Date(timeIntervalSince1970: 1_800_000_300)
        let rule = OneShotWindowRule(
            app: "Google Chrome",
            display: "1",
            stagePosition: 4,
            follow: false,
            returnFocusWindowID: workWin.id,
            returnDisplayID: display1.id.rawValue,
            createdAt: t0,
            ttlSeconds: 60
        )
        #expect(oneShotStore.add(rule, now: t0))

        let provider = PowerUserProvider(displays: [display1], windows: [workWin, newChrome])
        provider.focusedID = newChrome.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let maintainer = LayoutMaintainer(
            service: snapshots,
            events: EventLog(),
            ruleEngine: nil,
            store: store,
            oneShotRules: oneShotStore,
            now: { t0.addingTimeInterval(1) }
        )

        _ = maintainer.tick(cause: "ax:created")

        let postScope = try #require(store.state().scopes.first { $0.displayID == display1.id })
        // La stage 4 a été créée proprement, sans mélanger dans la stage 3 ni toucher Work (8).
        #expect(postScope.stages.first { $0.id == StageID(rawValue: "4") }?.members.contains { $0.windowID == newChrome.id } == true)
        #expect(postScope.stages.first { $0.id == StageID(rawValue: "3") }?.members.contains { $0.windowID == newChrome.id } == false)
        #expect(postScope.activeStageID == StageID(rawValue: "8"))
        #expect(provider.focusedID == workWin.id)
        #expect(oneShotStore.list(now: t0.addingTimeInterval(2)).isEmpty)
    }

    @Test
    func persistentRuleCommandRegexMatchesPlaywrightOnlyAndRestoresFocusWhenNoFollow() throws {
        let playwrightRule = WindowRule(
            id: "playwright-chrome-stage4",
            enabled: true,
            priority: 100,
            match: RuleMatch(
                appRegex: "^(Google Chrome|Chromium|com\\.google\\.Chrome)$",
                commandRegex: "--(remote-debugging-pipe|enable-automation)|playwright_chromiumdev_profile"
            ),
            action: RuleAction(assignStage: "4", follow: false)
        )
        #expect(WindowRuleValidator.validate([playwrightRule]).isEmpty)

        let invalidRule = WindowRule(
            id: "bad-command-regex",
            match: RuleMatch(commandRegex: "[invalid"),
            action: RuleAction(assignStage: "4", follow: false)
        )
        #expect(WindowRuleValidator.validate([invalidRule]).contains { $0.path == "rules[0].match.command_regex" })

        let chromeWin = makeWindow(401, app: "Google Chrome", bundleID: "com.google.Chrome", title: "about:blank", pid: 0, x: 140)
        #expect(WindowRuleMatcher.matches(
            rule: playwrightRule,
            window: chromeWin,
            context: WindowRuleMatchContext(commandLine: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome --remote-debugging-pipe --user-data-dir=/var/folders/x/playwright_chromiumdev_profile-abc")
        ))
        #expect(!WindowRuleMatcher.matches(
            rule: playwrightRule,
            window: chromeWin,
            context: WindowRuleMatchContext(commandLine: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
        ))

        // Vérifie la restitution du focus sur une règle persistante avec follow = false dans LayoutMaintainer.
        let store = StageStore(path: tempPath("spec172-persistent-rule-silent-focus"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }
        let workWin = makeWindow(101, app: "T3 Code", bundleID: "com.t3tools.t3code", title: "Work", x: 100)
        let autoWin = makeWindow(402, app: "PlaywrightBrowser", bundleID: "com.test.playwright", title: "about:blank", pid: 9200, x: 140)
        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "8"), stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", focusedWindowID: workWin.id, members: [
                    PersistentStageMember(windowID: workWin.id, bundleID: workWin.bundleID, title: workWin.title, frame: workWin.frame)
                ])
            ])
        ], activeDisplayID: display1.id))

        let persistentRule = WindowRule(
            id: "auto-stage4",
            priority: 100,
            match: RuleMatch(app: "PlaywrightBrowser"),
            action: RuleAction(assignStage: "4", follow: false)
        )
        let provider = PowerUserProvider(displays: [display1], windows: [workWin, autoWin])
        provider.focusedID = autoWin.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let maintainer = LayoutMaintainer(
            service: snapshots,
            events: EventLog(),
            ruleEngine: WindowRuleEngine(rules: [persistentRule]),
            store: store,
            oneShotRules: OneShotWindowRulesStore()
        )

        _ = maintainer.tick(cause: "ax:created")

        let postScope = try #require(store.state().scopes.first { $0.displayID == display1.id })
        #expect(postScope.stages.first { $0.id == StageID(rawValue: "4") }?.members.contains { $0.windowID == autoWin.id } == true)
        #expect(postScope.activeStageID == StageID(rawValue: "8"))
        #expect(provider.focusedID == workWin.id)
    }

    @Test
    func procArgs2ParserExtractsOnlyArgvAndExcludesEnvironment() {
        var raw = Data()
        var argc: Int32 = 3
        withUnsafeBytes(of: &argc) { raw.append(contentsOf: $0) }
        raw.append(contentsOf: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome".utf8)
        raw.append(contentsOf: [0, 0, 0, 0]) // NUL + padding d'alignement
        raw.append(contentsOf: "Google Chrome".utf8); raw.append(0)
        raw.append(contentsOf: "--remote-debugging-pipe".utf8); raw.append(0)
        raw.append(contentsOf: "--user-data-dir=/tmp/playwright_chromiumdev_profile-42".utf8); raw.append(0)
        raw.append(contentsOf: "API_SECRET=do_not_expose".utf8); raw.append(0)

        let parsed = LiveSystemSnapshotProvider.parseProcArgs2(raw)
        #expect(parsed == "Google Chrome --remote-debugging-pipe --user-data-dir=/tmp/playwright_chromiumdev_profile-42")
        #expect(!parsed.contains("API_SECRET"))
        #expect(!LiveSystemSnapshotProvider.resolveProcessCommandLine(pid: getpid()).isEmpty)
    }

    @Test
    @MainActor
    func cliRouterAcceptsCommandRegexOnAddOnceAndRejectsInvalidRegex() throws {
        let store = StageStore(path: tempPath("spec172-cli-command-regex"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }
        let provider = PowerUserProvider(displays: [display1], windows: [])
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let oneShotStore = OneShotWindowRulesStore()
        let router = CLICommandRouter(makeService: { _ in snapshots }, oneShotRules: oneShotStore)

        let ok = router.run([
            "rules", "add-once",
            "--bundle-id", "com.google.Chrome",
            "--command-regex", "--remote-debugging-pipe",
            "--stage", "4",
            "--no-follow",
            "--json"
        ])
        #expect(ok.exitCode == 0)
        #expect(oneShotStore.list().first?.commandRegex == "--remote-debugging-pipe")

        let invalid = router.run([
            "rules", "add-once",
            "--bundle-id", "com.google.Chrome",
            "--command-regex", "[unterminated",
            "--stage", "4",
            "--no-follow"
        ])
        #expect(invalid.exitCode == 64)
    }

    @Test
    @MainActor
    func stageAssignPositionCreateFlagCreatesDedicatedStageWhileDefaultStaysStrictWithHint() throws {
        let store = StageStore(path: tempPath("spec172-stage-assign-position-create"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let workWin = makeWindow(101, app: "T3 Code", bundleID: "com.t3tools.t3code", title: "Work", x: 100)
        let targetWin = makeWindow(202, app: "Google Chrome", bundleID: "com.google.Chrome", title: "Parix", x: 140)
        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "8"), stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", focusedWindowID: workWin.id, members: [
                    PersistentStageMember(windowID: workWin.id, bundleID: workWin.bundleID, title: workWin.title, frame: workWin.frame),
                    PersistentStageMember(windowID: targetWin.id, bundleID: targetWin.bundleID, title: targetWin.title, frame: targetWin.frame)
                ])
            ])
        ], activeDisplayID: display1.id))

        let provider = PowerUserProvider(displays: [display1], windows: [workWin, targetWin])
        provider.focusedID = workWin.id
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let router = CLICommandRouter(makeService: { _ in snapshots })

        // Sans --create : reste strict (`not found`) et indique exactement pourquoi + comment créer.
        let strictResp = router.run(["stage", "assign-position", "4", "--window", "202", "--no-follow"])
        #expect(strictResp.exitCode != 0)
        #expect(strictResp.stdout.contains("not found") || strictResp.stderr.contains("not found"))
        #expect(strictResp.stdout.contains("--create") || strictResp.stderr.contains("--create"))

        // Avec --create : crée la stage 4 et place silencieusement sans toucher Work (8).
        let createResp = router.run(["stage", "assign-position", "4", "--window", "202", "--no-follow", "--create"])
        #expect(createResp.exitCode == 0)
        let postScope = try #require(store.state().scopes.first { $0.displayID == display1.id })
        #expect(postScope.stages.first { $0.id == StageID(rawValue: "4") }?.members.contains { $0.windowID == targetWin.id } == true)
        #expect(postScope.activeStageID == StageID(rawValue: "8"))
    }

    @Test
    func stageListIncludesRailPositionAndLiveWindowCountWithoutBreakingPrefixColumns() throws {
        let store = StageStore(path: tempPath("spec172-stage-list-pos-live"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let workWin = makeWindow(101, app: "T3 Code", bundleID: "com.t3tools.t3code", title: "Work", x: 100)
        let deadWin = makeWindow(199, app: "OldApp", bundleID: "com.old.app", title: "Closed", x: 100)
        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "8"), stages: [
                PersistentStage(id: StageID(rawValue: "3"), name: "Stage 3", members: [
                    PersistentStageMember(windowID: deadWin.id, bundleID: deadWin.bundleID, title: deadWin.title, frame: deadWin.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", focusedWindowID: workWin.id, members: [
                    PersistentStageMember(windowID: workWin.id, bundleID: workWin.bundleID, title: workWin.title, frame: workWin.frame)
                ])
            ])
        ], activeDisplayID: display1.id))

        let provider = PowerUserProvider(displays: [display1], windows: [workWin])
        let snapshots = SnapshotService(provider: provider, frameWriter: PowerUserWriter(provider: provider), config: RoadieConfig(), stageStore: store)
        let output = StageCommandService(service: snapshots, store: store).list().message
        let lines = output.split(separator: "\n").map(String.init)
        #expect(lines.first == "ACTIVE\tID\tMODE\tWINDOWS\tNAME\tPOS\tLIVE")
        // Stage 3 a 1 membre persisté fermé mais 0 vivant et aucune position sur le rail (`-`).
        #expect(lines.contains { $0 == "\t3\tbsp\t1\tStage 3\t-\t0" || $0 == "\t3\tspatialBsp\t1\tStage 3\t-\t0" })
        // Work a 1 fenêtre vivante et position rail 1.
        #expect(lines.contains { $0 == "*\t8\tbsp\t1\tWork\t1\t1" || $0 == "*\t8\tspatialBsp\t1\tWork\t1\t1" })
    }

    @Test
    func inactiveOnlyPIDSecondaryPopupIsHiddenWhilePiPExcludedAndActivePIDPopupsStayVisible() throws {
        let store = StageStore(path: tempPath("spec172-hide-inactive-pid-popups"))
        defer { try? FileManager.default.removeItem(at: store.fileURL) }

        let workWin = makeWindow(101, app: "T3 Code", bundleID: "com.t3tools.t3code", title: "Work", pid: 5001, x: 100)
        // Chrome Playwright (PID 7001) entièrement parqué sur stage inactive 4.
        let pwChromeMain = makeWindow(201, app: "Google Chrome", bundleID: "com.google.Chrome", title: "Parix", pid: 7001, x: 140)
        let pwTranslatePopup = WindowSnapshot(
            id: WindowID(rawValue: 202),
            pid: 7001,
            appName: "Google Chrome",
            bundleID: "com.google.Chrome",
            title: "Translate this page?",
            frame: Rect(x: 300, y: 120, width: 320, height: 140),
            isOnScreen: true,
            isTileCandidate: false,
            subrole: "AXDialog",
            role: "AXWindow"
        )
        // Firefox (PID 7002) sur stage inactive 4, mais son PiP doit rester visible !
        let ffMain = makeWindow(203, app: "Firefox", bundleID: "org.mozilla.firefox", title: "Video", pid: 7002, x: 160)
        let ffPiP = WindowSnapshot(
            id: WindowID(rawValue: 204),
            pid: 7002,
            appName: "Firefox",
            bundleID: "org.mozilla.firefox",
            title: "Picture-in-Picture",
            frame: Rect(x: 900, y: 600, width: 420, height: 240),
            isOnScreen: true,
            isTileCandidate: false,
            subrole: "AXStandardWindow",
            role: "AXWindow"
        )
        // Popup appartenant au PID actif (5001, sur Work) -> ne doit jamais être masqué !
        let activePopup = WindowSnapshot(
            id: WindowID(rawValue: 205),
            pid: 5001,
            appName: "T3 Code",
            bundleID: "com.t3tools.t3code",
            title: "Quick Popup",
            frame: Rect(x: 400, y: 200, width: 280, height: 120),
            isOnScreen: true,
            isTileCandidate: false,
            subrole: "AXDialog",
            role: "AXWindow"
        )

        store.save(PersistentStageState(scopes: [
            PersistentStageScope(displayID: display1.id, activeStageID: StageID(rawValue: "8"), stages: [
                PersistentStage(id: StageID(rawValue: "8"), name: "Work", focusedWindowID: workWin.id, members: [
                    PersistentStageMember(windowID: workWin.id, bundleID: workWin.bundleID, title: workWin.title, frame: workWin.frame)
                ]),
                PersistentStage(id: StageID(rawValue: "4"), name: "Stage 4", members: [
                    PersistentStageMember(windowID: pwChromeMain.id, bundleID: pwChromeMain.bundleID, title: pwChromeMain.title, frame: pwChromeMain.frame),
                    PersistentStageMember(windowID: ffMain.id, bundleID: ffMain.bundleID, title: ffMain.title, frame: ffMain.frame)
                ])
            ])
        ], activeDisplayID: display1.id))

        let provider = PowerUserProvider(
            displays: [display1],
            windows: [workWin, pwChromeMain, pwTranslatePopup, ffMain, ffPiP, activePopup]
        )
        provider.focusedID = workWin.id
        let writer = PowerUserWriter(provider: provider)
        let snapshots = SnapshotService(provider: provider, frameWriter: writer, config: RoadieConfig(), stageStore: store)
        let maintainer = LayoutMaintainer(service: snapshots, events: EventLog(), ruleEngine: nil, store: store)

        _ = maintainer.tick(cause: "ax:created")

        // Le popup Translate du PID 7001 (100 % sur stage inactive 4) a été masqué hors écran.
        let hiddenTranslate = try #require(provider.windows().first { $0.id == pwTranslatePopup.id })
        #expect(HiddenWindowPlacement.isHidden(hiddenTranslate.frame.cgRect, in: [display1]))

        // Le Picture-in-Picture Firefox et le popup du PID actif 5001 restent intacts à l'écran.
        let stillVisiblePiP = try #require(provider.windows().first { $0.id == ffPiP.id })
        #expect(!HiddenWindowPlacement.isHidden(stillVisiblePiP.frame.cgRect, in: [display1]))
        let stillVisibleActivePopup = try #require(provider.windows().first { $0.id == activePopup.id })
        #expect(!HiddenWindowPlacement.isHidden(stillVisibleActivePopup.frame.cgRect, in: [display1]))
    }
}
