import CoreGraphics
import Foundation
import Testing
import TOMLKit
@testable import RoadieAX
@testable import RoadieCore
@testable import RoadieDaemon
@testable import RoadieStages

private final class StubAgentVisionProvider: AgentVisionProviding, @unchecked Sendable {
    var config: AgentConfig
    var windows: [WindowID: AgentResolvedWindow]
    var axItemsByAttempt: [[AgentScannedItem]]
    var ocrItemsByAttempt: [[AgentScannedItem]]
    var syntheticImage: CGImage?
    private let lock = NSLock()
    private var scanAttempt = 0
    private(set) var recordedEvents: [(action: String, ok: Bool, error: String?)] = []

    init(
        config: AgentConfig = AgentConfig(),
        windows: [AgentResolvedWindow] = [],
        axItemsByAttempt: [[AgentScannedItem]] = [[]],
        ocrItemsByAttempt: [[AgentScannedItem]] = [[]],
        syntheticImage: CGImage? = nil
    ) {
        self.config = config
        self.windows = Dictionary(uniqueKeysWithValues: windows.map { ($0.windowID, $0) })
        self.axItemsByAttempt = axItemsByAttempt
        self.ocrItemsByAttempt = ocrItemsByAttempt
        self.syntheticImage = syntheticImage
    }

    func agentConfig() -> AgentConfig { config }

    func resolveWindow(windowID: WindowID?) -> AgentResolvedWindow? {
        if let windowID { return windows[windowID] }
        return windows.values.sorted(by: { $0.windowID.rawValue < $1.windowID.rawValue }).first
    }

    func scanAX(window: AgentResolvedWindow) -> [AgentScannedItem] {
        let idx = lock.withLock { () -> Int in
            let current = scanAttempt
            scanAttempt += 1
            return current
        }
        guard !axItemsByAttempt.isEmpty else { return [] }
        return axItemsByAttempt[min(idx, axItemsByAttempt.count - 1)]
    }

    func captureImage(window: AgentResolvedWindow) -> CGImage? {
        syntheticImage
    }

    func recognizeOCR(image: CGImage, window: AgentResolvedWindow) -> [AgentScannedItem] {
        guard !ocrItemsByAttempt.isEmpty else { return [] }
        let idx = lock.withLock { max(0, scanAttempt - 1) }
        return ocrItemsByAttempt[min(idx, ocrItemsByAttempt.count - 1)]
    }

    func recordEvent(action: String, windowID: UInt32?, visibility: String?, elapsedMs: Int, ok: Bool, error: String?) {
        lock.withLock { recordedEvents.append((action, ok, error)) }
    }
}

private func makeSyntheticImage(width: Int, height: Int) -> CGImage? {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    ctx.setFillColor(red: 0.15, green: 0.25, blue: 0.45, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()
}

private func makeWindow(
    id: UInt32 = 101,
    appName: String = "Brave Browser",
    bundleID: String = "com.brave.Browser",
    title: String = "Budget ViGi360",
    frame: Rect = Rect(x: 5639, y: 25, width: 1400, height: 900),
    visibility: AgentWindowVisibility = .inactiveStage,
    warning: String? = "inactive_chromium_surface_may_be_stale"
) -> AgentResolvedWindow {
    AgentResolvedWindow(
        windowID: WindowID(rawValue: id),
        pid: 4242,
        appName: appName,
        bundleID: bundleID,
        title: title,
        frame: frame,
        visibility: visibility,
        freshnessWarning: warning
    )
}

@Suite("Spec 173 — Agent Vision, Scalpel, Security & Exact Resize")
struct Spec173AgentVisionAndResizeTests {

    @Test func agentConfigDefaultsTomlRoundTripAndHardBlacklist() throws {
        let defaults = AgentConfig()
        #expect(defaults.enabled == true)
        #expect(defaults.blockedBundles.isEmpty)
        // Liste noire intégrée impossible à contourner même quand blocked_bundles = [].
        #expect(defaults.isBlocked(bundleID: "org.keepassxc.keepassxc", appName: "KeePassXC"))
        #expect(defaults.isBlocked(bundleID: "com.1password.1password", appName: "1Password"))
        #expect(defaults.isBlocked(bundleID: "com.bitwarden.desktop", appName: "Bitwarden"))
        #expect(defaults.isBlocked(bundleID: "com.apple.keychainaccess", appName: "Keychain Access"))
        #expect(defaults.isBlocked(bundleID: nil, appName: "Trousseau d'accès"))
        #expect(!defaults.isBlocked(bundleID: "com.brave.Browser", appName: "Brave Browser"))

        let toml = """
        [agent]
        enabled = false
        blocked_bundles = ["com.example.BankingApp"]
        """
        let decoded = try TOMLDecoder().decode(RoadieConfig.self, from: toml)
        #expect(decoded.agent.enabled == false)
        #expect(decoded.agent.blockedBundles == ["com.example.BankingApp"])
        #expect(decoded.agent.isBlocked(bundleID: "com.example.bankingapp", appName: "Bank"))
        // La liste noire intégrée reste toujours active.
        #expect(decoded.agent.isBlocked(bundleID: "org.keepassxc.keepassxc", appName: "KeePassXC"))
        let tempToml = FileManager.default.temporaryDirectory.appendingPathComponent("roadie-agent-\(UUID().uuidString).toml")
        try toml.write(to: tempToml, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tempToml) }
        let report = RoadieConfigLoader.validate(path: tempToml.path)
        #expect(!report.hasErrors)
        #expect(report.items.allSatisfy { $0.level == .ok })
    }

    @Test func securityGuardBlocksPasswordManagersAndSecureAXFields() {
        #expect(AgentSecurityGuard.isSecureAXNode(role: "AXSecureTextField", subrole: nil))
        #expect(AgentSecurityGuard.isSecureAXNode(role: "AXTextField", subrole: "AXSecureTextField"))
        #expect(!AgentSecurityGuard.isSecureAXNode(role: "AXTextField", subrole: nil))

        let keepass = makeWindow(id: 91, appName: "KeePassXC", bundleID: "org.keepassxc.keepassxc", title: "Coffre.kdbx", visibility: .active, warning: nil)
        let provider = StubAgentVisionProvider(
            windows: [keepass],
            axItemsByAttempt: [[AgentScannedItem(source: "ax", role: "AXStaticText", text: "secret-password", rect: Rect(x: 10, y: 10, width: 100, height: 20))]],
            syntheticImage: makeSyntheticImage(width: 2800, height: 1800)
        )
        let vision = AgentVisionService(provider: provider)

        let findRes = vision.find(query: "secret", windowID: WindowID(rawValue: 91))
        #expect(!findRes.ok)
        #expect(findRes.error == "blocked_sensitive_app")
        #expect(findRes.matches.isEmpty)

        let readRes = vision.read(windowID: WindowID(rawValue: 91))
        #expect(!readRes.ok)
        #expect(readRes.error == "blocked_sensitive_app")

        let capRes = vision.capture(windowID: WindowID(rawValue: 91))
        #expect(!capRes.ok)
        #expect(capRes.error == "blocked_sensitive_app")

        let waitRes = vision.wait(query: "secret", windowID: WindowID(rawValue: 91), timeoutSeconds: 5, intervalSeconds: 0.1)
        #expect(!waitRes.ok)
        #expect(!waitRes.timedOut)
        #expect(waitRes.attempts == 1)
        #expect(waitRes.error == "blocked_sensitive_app")
    }

    @Test func disabledAgentModuleRefusesAllOperations() {
        let win = makeWindow()
        let provider = StubAgentVisionProvider(config: AgentConfig(enabled: false), windows: [win])
        let vision = AgentVisionService(provider: provider)
        #expect(vision.find(query: "écart", windowID: win.windowID).error == "agent_disabled")
        #expect(vision.read(windowID: win.windowID).error == "agent_disabled")
        #expect(vision.capture(windowID: win.windowID).error == "agent_disabled")
        #expect(vision.wait(query: "écart", windowID: win.windowID, timeoutSeconds: 2).error == "agent_disabled")
    }

    @Test func geometryCropSupportsPadPadXYBoxRectAndClamping() throws {
        let winSize = CGSize(width: 1400, height: 900)
        let match = Rect(x: 500, y: 300, width: 60, height: 20)

        // --pad-x / --pad-y asymétriques
        let asym = AgentVisionGeometry.computeCropRect(around: match, in: winSize, padX: 200, padY: 100, box: nil)
        #expect(asym == Rect(x: 300, y: 200, width: 460, height: 220))

        // --box WxH exact centré
        let boxed = AgentVisionGeometry.computeCropRect(around: match, in: winSize, padX: 160, padY: 160, box: CGSize(width: 500, height: 300))
        #expect(boxed == Rect(x: 280, y: 160, width: 500, height: 300))

        // Clamping près du bord haut-gauche
        let edgeMatch = Rect(x: 10, y: 10, width: 40, height: 20)
        let edgeBox = AgentVisionGeometry.computeCropRect(around: edgeMatch, in: winSize, box: CGSize(width: 400, height: 200))
        #expect(edgeBox == Rect(x: 0, y: 0, width: 400, height: 200))

        // Parseurs
        #expect(AgentVisionGeometry.parseSize("500x300") == CGSize(width: 500, height: 300))
        #expect(AgentVisionGeometry.parseSize("1280×800") == CGSize(width: 1280, height: 800))
        #expect(AgentVisionGeometry.parseSize("0x300") == nil)
        #expect(AgentVisionGeometry.parseRect("10,20,300,400") == Rect(x: 10, y: 20, width: 300, height: 400))
        #expect(AgentVisionGeometry.parseRect("10,20,0,400") == nil)

        // Rognage 2x Retina (2800x1800 -> box 500x300 pt = 1000x600 px)
        let img = try #require(makeSyntheticImage(width: 2800, height: 1800))
        let cropped = try #require(AgentVisionGeometry.cropImage(img, windowSize: winSize, relativeRect: boxed))
        #expect(cropped.width == 1000)
        #expect(cropped.height == 600)
    }

    @Test func multipleOccurrencesHandledAcrossFindAndCaptureModes() throws {
        let win = makeWindow()
        let items: [AgentScannedItem] = [
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "Écart total : +12 k€", rect: Rect(x: 120, y: 700, width: 220, height: 22)),
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "Écart budget Q1", rect: Rect(x: 120, y: 140, width: 180, height: 22)),
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "Écart constaté lot 2", rect: Rect(x: 420, y: 380, width: 210, height: 22)),
        ]
        let img = try #require(makeSyntheticImage(width: 2800, height: 1800))
        let provider = StubAgentVisionProvider(windows: [win], axItemsByAttempt: [items], syntheticImage: img)
        let vision = AgentVisionService(provider: provider)

        // 1. find : trie haut -> bas, insensible aux accents (« ecart » trouve « Écart »)
        let found = vision.find(query: "ecart", windowID: win.windowID, source: .ax)
        #expect(found.ok)
        #expect(found.matchCount == 3)
        #expect(found.window?.visibility == .inactiveStage)
        #expect(found.matches.map(\.index) == [0, 1, 2])
        #expect(found.matches[0].lineText == "Écart budget Q1")
        #expect(found.matches[1].lineText == "Écart constaté lot 2")
        #expect(found.matches[2].lineText == "Écart total : +12 k€")

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("roadie-spec173-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }

        // 2. capture défaut (--occurrence 0) : rogne l'occurrence 0 ET renvoie les 2 autres dans otherMatches
        let out0 = dir.appendingPathComponent("occ0.png").path
        let cap0 = vision.capture(windowID: win.windowID, outPath: out0, around: "écart", occurrence: .index(0), box: CGSize(width: 400, height: 200), source: .ax)
        #expect(cap0.ok)
        #expect(cap0.matchCount == 3)
        #expect(cap0.selectedOccurrence == 0)
        #expect(cap0.otherMatches.map(\.index) == [1, 2])
        #expect(cap0.imageWidth == 800)
        #expect(cap0.imageHeight == 400)
        #expect(FileManager.default.fileExists(atPath: out0))

        // 3. capture --occurrence union
        let outUnion = dir.appendingPathComponent("union.png").path
        let capUnion = vision.capture(windowID: win.windowID, outPath: outUnion, around: "écart", occurrence: .union, padX: 20, padY: 20, source: .ax)
        #expect(capUnion.ok)
        #expect(capUnion.occurrenceMode == "union")
        #expect(capUnion.outputs.count == 1)
        #expect((capUnion.cropRect?.height ?? 0) >= 580)
        #expect(FileManager.default.fileExists(atPath: outUnion))

        // 4. capture --occurrence all : génère 3 fichiers indexés
        let outAll = dir.appendingPathComponent("all.png").path
        let capAll = vision.capture(windowID: win.windowID, outPath: outAll, around: "écart", occurrence: .all, box: CGSize(width: 300, height: 150), source: .ax)
        #expect(capAll.ok)
        #expect(capAll.outputs.count == 3)
        for idx in 0..<3 {
            let expectedPath = AgentVisionGeometry.indexedOutputPath(basePath: outAll, index: idx)
            #expect(capAll.outputs[idx].occurrence == idx)
            #expect(capAll.outputs[idx].path == expectedPath)
            #expect(FileManager.default.fileExists(atPath: expectedPath))
        }
    }

    @Test func readExtractsCompactRegionAroundMatch() {
        let win = makeWindow()
        let items: [AgentScannedItem] = [
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "En-tête lointain", rect: Rect(x: 20, y: 10, width: 200, height: 20)),
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "Écart budget", rect: Rect(x: 200, y: 400, width: 140, height: 20)),
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "+14 200 €", rect: Rect(x: 360, y: 400, width: 100, height: 20)),
        ]
        let provider = StubAgentVisionProvider(windows: [win], axItemsByAttempt: [items])
        let vision = AgentVisionService(provider: provider)

        let res = vision.read(windowID: win.windowID, source: .ax, around: "écart", padX: 250, padY: 50)
        #expect(res.ok)
        #expect(res.itemCount == 2)
        #expect(res.text.contains("Écart budget"))
        #expect(res.text.contains("+14 200 €"))
        #expect(!res.text.contains("En-tête lointain"))
    }

    @Test func waitMatchesDelayedTextAndSupportsAbsentAndTimeout() {
        let win = makeWindow()
        let empty: [AgentScannedItem] = [
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "Chargement...", rect: Rect(x: 50, y: 50, width: 120, height: 20)),
        ]
        let ready: [AgentScannedItem] = [
            AgentScannedItem(source: "ax", role: "AXStaticText", text: "Export terminé", rect: Rect(x: 50, y: 50, width: 150, height: 20)),
        ]
        let provider = StubAgentVisionProvider(windows: [win], axItemsByAttempt: [empty, ready])
        let vision = AgentVisionService(provider: provider)

        let appeared = vision.wait(query: "Export terminé", windowID: win.windowID, source: .ax, timeoutSeconds: 1.5, intervalSeconds: 0.02)
        #expect(appeared.ok && appeared.matched && !appeared.timedOut)
        #expect(appeared.attempts == 2)

        // --absent : attend que "Chargement" disparaisse
        let absentProvider = StubAgentVisionProvider(windows: [win], axItemsByAttempt: [empty, ready])
        let absentRes = AgentVisionService(provider: absentProvider).wait(query: "Chargement", windowID: win.windowID, source: .ax, timeoutSeconds: 1.5, intervalSeconds: 0.02, absent: true)
        #expect(absentRes.ok && absentRes.matched && absentRes.absent)
        #expect(absentRes.attempts == 2)

        // timeout
        let timeoutProvider = StubAgentVisionProvider(windows: [win], axItemsByAttempt: [empty])
        let timedOut = AgentVisionService(provider: timeoutProvider).wait(query: "Jamais présent", windowID: win.windowID, source: .ax, timeoutSeconds: 0.08, intervalSeconds: 0.02)
        #expect(!timedOut.ok && !timedOut.matched && timedOut.timedOut)
        #expect(timedOut.error == "timeout")
    }

    @Test func socketRoutingTimeoutAndRelativeOutPathResolution() {
        #expect(CLICommandRouter.isDaemonRouted(["agent", "find", "écart", "--window", "42"]))
        #expect(CLICommandRouter.isBackgroundDaemonCommand(["agent", "wait", "--text", "OK"]))
        #expect(!CLICommandRouter.isBackgroundDaemonCommand(["window", "resize", "--size", "1200x800"]))

        #expect(CommandSocketClient.responseTimeout(for: ["focus", "left"]) == 5)
        #expect(CommandSocketClient.responseTimeout(for: ["agent", "capture", "--window", "42"]) == 15)
        #expect(CommandSocketClient.responseTimeout(for: ["agent", "wait", "--text", "OK", "--timeout", "30"]) == 35)
        #expect(CommandSocketClient.responseTimeout(for: ["agent", "wait", "--text", "OK", "--timeout", "999"]) == 130)

        let resolved = CommandSocketServer.resolvingPaths(["agent", "capture", "--out", "crop.png"], cwd: "/tmp/demo")
        #expect(resolved == ["agent", "capture", "--out", "/tmp/demo/crop.png"])
    }

    @Test func exactWindowResizeAppliesSizeWithoutStealingFocus() throws {
        let display = DisplaySnapshot(
            id: DisplayID(rawValue: "d1"),
            index: 1,
            name: "Main",
            frame: Rect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: Rect(x: 0, y: 25, width: 1920, height: 1055),
            isMain: true
        )
        let win1 = WindowSnapshot(
            id: WindowID(rawValue: 10),
            pid: 100,
            appName: "Firefox",
            bundleID: "org.mozilla.firefox",
            title: "Active",
            frame: Rect(x: 10, y: 30, width: 900, height: 900),
            isOnScreen: true,
            isTileCandidate: true
        )
        let win2 = WindowSnapshot(
            id: WindowID(rawValue: 20),
            pid: 200,
            appName: "Chrome",
            bundleID: "com.google.Chrome",
            title: "Hidden Stage",
            frame: Rect(x: 1919, y: 30, width: 800, height: 600),
            isOnScreen: true,
            isTileCandidate: true
        )
        let provider = PowerUserProvider(displays: [display], windows: [win1, win2])
        provider.focusedID = win1.id
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("roadie-resize-173-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let stageStore = StageStore(path: tempDir.appendingPathComponent("stages.json").path)
        let service = SnapshotService(
            provider: provider,
            frameWriter: PowerUserWriter(provider: provider),
            config: RoadieConfig(),
            stageStore: stageStore,
            events: EventLog(path: tempDir.appendingPathComponent("events.jsonl").path)
        )
        let cmd = WindowCommandService(service: service, stageStore: stageStore)

        // Redimensionner win2 (sur stage inactive) : origine préservée, focus conservé sur win1.
        let res = cmd.resize(windowID: win2.id, size: CGSize(width: 1280, height: 800))
        #expect(res.changed)
        #expect(res.outcome == .changed)
        let updatedWin2 = provider.windows().first(where: { $0.id == win2.id })
        #expect(updatedWin2?.frame == Rect(x: 1919, y: 30, width: 1280, height: 800))
        #expect(provider.focusedID == win1.id)

        // Taille trop petite refusée proprement.
        let bad = cmd.resize(windowID: win2.id, size: CGSize(width: 40, height: 40))
        #expect(!bad.changed)
        #expect(bad.outcome == .failed)
    }

    @Test func moduleCatalogContainsAgentToggle() throws {
        let module = try #require(RoadieModuleCatalog.all.first(where: { $0.settingID == "agent.enabled" }))
        #expect(!module.offByDefault)
        #expect(SettingsCatalog.find(id: "agent.enabled")?.defaultValue == .bool(true))
    }
}
