import Foundation
import RoadieAX
import RoadieCore

enum WindowSwitcherAction: String, CaseIterable {
    case close
    case minimize
    case hideApp
    case quitApp
    case maximize
    case fullscreen
    case summon
}

struct WindowSwitcherService {
    private struct Draft {
        var window: WindowSnapshot
        let scope: StageScope
        let displayName: String
        let desktopName: String
        let stageName: String
    }

    private let service: SnapshotService
    @MainActor private static var lastKnownPersisted: [String: PersistentStageState] = [:]

    init(service: SnapshotService = SnapshotService()) {
        self.service = service.withoutObservationPersistence()
    }

    /// Repli immédiat strictement en mémoire (0 IPC AX, 0 lecture disque) si la machine chargée ralentit `load()` (Lot J).
    @MainActor
    func provisionalLoad() -> (entries: [WindowSwitcherEntry], context: WindowSwitcherContext)? {
        guard let snapshot = service.cachedGestureSnapshot() else { return nil }
        let persisted = Self.lastKnownPersisted[service.effectiveStageStore.fileURL.path] ?? PersistentStageState()
        let drafts = collectDrafts(snapshot: snapshot, persisted: persisted)
        let entries = drafts.map { draft in
            WindowSwitcherEntry(
                window: draft.window,
                scope: draft.scope,
                displayName: draft.displayName,
                desktopName: draft.desktopName,
                stageName: draft.stageName,
                isMinimized: false,
                isHidden: false,
                isFullscreen: draft.window.furniture?.isNativeFullscreen ?? false,
                visibilityKnown: draft.window.isOnScreen
            )
        }
        let systemFocusedID = WindowSwitcherFocusHistory.shared.recentIDs.first { id in
            snapshot.windows.contains { $0.window.id == id }
        }
        return (entries, context(snapshot: snapshot, systemFocusedID: systemFocusedID))
    }

    @MainActor
    func load() async -> (entries: [WindowSwitcherEntry], context: WindowSwitcherContext, snapshot: DaemonSnapshot?, persisted: PersistentStageState) {
        // Une acquisition invalidée n'est pas une liste vide. Même reprise bornée pour
        // l'ouverture et le rechargement ; aucune lecture AX ni disque sur le fil principal (Lot J).
        let readFocused = service.focusedWindowReader()
        let stageStore = service.effectiveStageStore
        let focusedTask = Task.detached(priority: .userInitiated) { () -> WindowID? in
            guard !Task.isCancelled else { return nil }
            return readFocused()
        }
        let persistedTask = Task.detached(priority: .userInitiated) { () -> (state: PersistentStageState, stamp: [Int64])? in
            guard !Task.isCancelled else { return nil }
            let path = stageStore.fileURL.path
            let before = fileModificationStamp(path)
            let state = stageStore.state()
            let after = fileModificationStamp(path)
            guard !Task.isCancelled else { return nil }
            return (state, before == after ? after : [])
        }
        let acquiredOutcome: (snapshot: DaemonSnapshot?, attempts: Int, focusedID: WindowID?, persisted: (state: PersistentStageState, stamp: [Int64])?) = await withTaskCancellationHandler {
            var acquired: DaemonSnapshot?
            var attempts = 0
            for attempt in 0...3 {
                guard !Task.isCancelled else { break }
                attempts += 1
                acquired = await service.readerSnapshot(followFocus: false, reuseAnyRecent: true)
                if acquired != nil || Task.isCancelled { break }
                service.effectiveEvents.append(RoadieEvent(type: "switcher.acquisition", details: [
                    "state": "retry", "attempt": String(attempts)
                ]))
                if attempt < 3 {
                    do { try await Task.sleep(for: .milliseconds(100)) }
                    catch { break }
                }
            }
            guard !Task.isCancelled, let acquired else {
                focusedTask.cancel()
                persistedTask.cancel()
                return (nil, attempts, nil, nil)
            }
            let focusedID = await focusedTask.value
            let persisted = await persistedTask.value
            return (acquired, attempts, focusedID, persisted)
        } onCancel: {
            focusedTask.cancel()
            persistedTask.cancel()
        }
        guard !Task.isCancelled, let snapshot = acquiredOutcome.snapshot else {
            if !Task.isCancelled {
                service.effectiveEvents.append(RoadieEvent(type: "switcher.acquisition", details: [
                    "state": "unavailable", "attempts": String(acquiredOutcome.attempts)
                ]))
            }
            return ([], WindowSwitcherContext(), nil, PersistentStageState())
        }
        let currentStamp = fileModificationStamp(stageStore.fileURL.path)
        let persisted: PersistentStageState
        if let preloaded = acquiredOutcome.persisted, !preloaded.stamp.isEmpty, preloaded.stamp == currentStamp {
            persisted = preloaded.state
        } else {
            let reloadTask = Task.detached(priority: .userInitiated) { () -> PersistentStageState in
                guard !Task.isCancelled else { return PersistentStageState() }
                return stageStore.state()
            }
            persisted = await withTaskCancellationHandler {
                await reloadTask.value
            } onCancel: {
                reloadTask.cancel()
            }
            guard !Task.isCancelled else { return ([], WindowSwitcherContext(), nil, PersistentStageState()) }
        }
        Self.lastKnownPersisted[stageStore.fileURL.path] = persisted
        let drafts = collectDrafts(snapshot: snapshot, persisted: persisted)
        let axStates = await accessibilityStates(for: drafts)
        guard !Task.isCancelled else { return ([], WindowSwitcherContext(), nil, PersistentStageState()) }
        let retired = await Self.retiredWindowsAsync(axStates)
        guard !Task.isCancelled else { return ([], WindowSwitcherContext(), nil, PersistentStageState()) }
        let entries = drafts.filter { !retired.contains($0.window.id) }.map { draft -> WindowSwitcherEntry in
            let ax = axStates[draft.window.id]
            var window = draft.window
            if let appName = ax?.appName { window.appName = appName }
            if let title = ax?.title, !title.isEmpty { window.title = title }
            return WindowSwitcherEntry(
                window: window,
                scope: draft.scope,
                displayName: draft.displayName,
                desktopName: draft.desktopName,
                stageName: draft.stageName,
                isMinimized: ax?.isMinimized ?? false,
                isHidden: ax?.isHidden ?? false,
                isFullscreen: ax?.isFullscreen ?? window.furniture?.isNativeFullscreen ?? false,
                visibilityKnown: window.isOnScreen || ax?.visibilityKnown == true
            )
        }
        guard !Task.isCancelled else { return ([], WindowSwitcherContext(), nil, PersistentStageState()) }
        service.effectiveEvents.append(RoadieEvent(type: "switcher.acquisition", details: [
            "state": "ready", "attempts": String(acquiredOutcome.attempts),
            "observed": String(snapshot.windows.count), "entries": String(entries.count)
        ]))
        // Fenêtre réellement au premier plan selon macOS : lue hors MainActor en parallèle du relevé.
        return (entries, context(snapshot: snapshot, systemFocusedID: acquiredOutcome.focusedID), snapshot, persisted)
    }

    func activate(_ entry: WindowSwitcherEntry) -> WindowCommandResult {
        let generation = PlacementGeneration.shared.next()
        let snapshot = service.fastCommandSnapshot(followFocus: false)
        guard ProcessLiveness.isAlive(entry.window.pid) else {
            return .failure("switcher activate: application not running")
        }
        guard isStillOpen(entry, in: snapshot) else {
            return .failure("switcher activate: window \(entry.id.rawValue) no longer exists")
        }
        let store = service.effectiveStageStore
        let state = store.state()
        guard let owner = state.stageScope(for: entry.id) else {
            return .failure("switcher activate: window \(entry.id.rawValue) has no owner stage")
        }
        let live = snapshot.windows.first { $0.window.id == entry.id }?.window
        let target = live ?? entry.window
        guard target.matchesOwner(bundleID: entry.window.bundleID, pid: entry.window.pid) else {
            return .failure("switcher activate: window owner changed")
        }
        let member = state.scopes.first { $0.displayID == owner.displayID && $0.desktopID == owner.desktopID }?
            .stages.first { $0.id == owner.stageID }?.members.first { $0.windowID == entry.id }
        let rememberedFullscreen = member?.presentationState == .nativeFullscreen
            && member?.pid == target.pid && member?.bundleID == target.bundleID && member?.confirmedClosedAt == nil
        func prepareTarget() -> Bool {
            !entry.isHidden || WindowSwitcherWindowAccess.unhideApplication(pid: target.pid, bundleID: target.bundleID) == .performed
        }
        // Un plein écran natif appartient à un espace macOS. Ne pas basculer le bureau
        // Roadie ni appliquer sa disposition, même si le plein écran reste inaccessible.
        if live?.furniture?.isNativeFullscreen ?? (entry.isFullscreen || rememberedFullscreen) {
            guard generation == PlacementGeneration.shared.current, prepareTarget() else {
                return .failure("switcher activate: fullscreen unavailable")
            }
            let outcome = service.focusOnOtherSpace(target)
            let success = outcome.focused && generation == PlacementGeneration.shared.current
            var details = ["windowID": String(entry.id.rawValue), "bundleID": target.bundleID,
                           "nativeFullscreen": "true", "opened": String(outcome.opened), "remote": String(outcome.remote),
                           "focused": String(outcome.focused), "waitedMs": String(outcome.waitedMs)]
            service.effectiveEvents.append(RoadieEvent(type: "window.switcher_space_focus", scope: owner, details: details))
            if !success { details["reason"] = outcome.focused ? "superseded" : "fullscreen not reached" }
            service.effectiveEvents.append(RoadieEvent(type: success ? "window.switcher_focused" : "window.switcher_focus_failed",
                                                      scope: owner, details: details))
            return success ? WindowCommandResult(message: "switcher activate: fullscreen focused", changed: true)
                : .failure("switcher activate: fullscreen not confirmed")
        }
        return WindowBookmarkCommandService(service: service, store: store).focusWindow(
            target,
            in: owner,
            snapshot: snapshot,
            generation: generation,
            label: "switcher activate",
            cause: "switcher.activate",
            eventPrefix: "window.switcher",
            requireOwnership: true,
            prepareTarget: prepareTarget,
            details: [
                "windowID": String(entry.id.rawValue),
                "bundleID": entry.window.bundleID,
                "title": entry.window.title,
                "displayID": owner.displayID.rawValue,
                "desktopID": String(owner.desktopID.rawValue),
                "stageID": owner.stageID.rawValue
            ]
        )
    }

    func perform(_ action: WindowSwitcherAction, on entry: WindowSwitcherEntry) -> WindowCommandResult {
        let snapshot = service.snapshot(followFocus: false)
        let label = "switcher \(action.rawValue): window=\(entry.id.rawValue)"
        guard ProcessLiveness.isAlive(entry.window.pid), isStillOpen(entry, in: snapshot) else {
            return .failure("\(label): window no longer exists")
        }
        let pid = entry.window.pid
        switch action {
        case .close:
            return report(WindowSwitcherWindowAccess.close(entry.id, pid: pid), label: label)
        case .minimize:
            return report(WindowSwitcherWindowAccess.minimize(entry.id, pid: pid), label: label)
        case .hideApp:
            return report(WindowSwitcherWindowAccess.hideApplication(pid: pid, bundleID: entry.window.bundleID), label: label)
        case .quitApp:
            return report(WindowSwitcherWindowAccess.quitApplication(pid: pid, bundleID: entry.window.bundleID), label: label)
        case .maximize, .fullscreen:
            let activation = activate(entry)
            guard activation.changed, activation.outcome != .failed else { return activation }
            let commands = WindowCommandService(service: service)
            return action == .maximize ? commands.toggleMaximize(windowID: entry.id) : commands.toggleFullscreen(windowID: entry.id)
        case .summon:
            return summonToActiveStage(entry, snapshot: snapshot)
        }
    }

    /// Rapatrie la fenêtre sélectionnée dans la stage active de l'écran actif et lui donne le focus (Spec 161).
    private func summonToActiveStage(_ entry: WindowSwitcherEntry, snapshot: DaemonSnapshot) -> WindowCommandResult {
        let generation = PlacementGeneration.shared.next()
        let store = service.effectiveStageStore
        var state = store.state()
        let focusedDisplayID: DisplayID? = snapshot.focusedWindowID.flatMap { focusedID in
            snapshot.windows.first(where: { $0.window.id == focusedID })?.scope?.displayID
        }
        guard let display = snapshot.displays.first(where: { $0.id == focusedDisplayID })
            ?? state.activeDisplayID.flatMap({ id in snapshot.displays.first(where: { $0.id == id }) })
            ?? snapshot.displays.first(where: \.isMain)
            ?? snapshot.displays.first
        else {
            return .failure("switcher summon: no active display")
        }
        let desktopID = state.currentDesktopID(for: display.id)
        let activeStageID = state.scope(displayID: display.id, desktopID: desktopID).activeStageID
        let targetScope = StageScope(displayID: display.id, desktopID: desktopID, stageID: activeStageID)
        let sourceScope = state.stageScope(for: entry.id)
        if sourceScope == targetScope {
            return activate(entry)
        }
        if entry.isHidden {
            _ = WindowSwitcherWindowAccess.unhideApplication(pid: entry.window.pid, bundleID: entry.window.bundleID)
        }
        let liveWindow = snapshot.windows.first { $0.window.id == entry.id }?.window ?? entry.window
        let defaultMode = service.effectiveConfig.tiling.defaultStrategy
        do {
            try store.mutateChecked { persisted in
                for index in persisted.scopes.indices {
                    persisted.scopes[index].remove(windowID: entry.id)
                }
                if let sourceScope, let sourceTree = persisted.bspTree(for: sourceScope) {
                    persisted.setBSPTree(sourceTree.removing(entry.id), for: sourceScope)
                }
                persisted.suppressRulePlacement(window: liveWindow)
                var destScope = persisted.scope(displayID: display.id, desktopID: desktopID)
                let usesTree = destScope.stages.first(where: { $0.id == activeStageID })?.mode.usesTreeEngine ?? defaultMode.usesTreeEngine
                destScope.assign(window: liveWindow, to: activeStageID, insertionIndex: nil, focusWindow: true, defaultMode: defaultMode)
                persisted.update(destScope)
                if usesTree {
                    var tree = persisted.bspTree(for: targetScope) ?? .empty
                    if !tree.windowIDs.contains(entry.id) {
                        if let anchor = tree.windowIDs.last {
                            tree = tree.inserting(entry.id, at: anchor, side: .right, in: display.visibleFrame.cgRect)
                        } else {
                            tree = .leaf(entry.id)
                        }
                        persisted.setBSPTree(tree, for: targetScope)
                    }
                }
            }
        } catch {
            return .persistenceFailure("switcher summon", error)
        }
        let affected = Set([targetScope, sourceScope].compactMap { $0 })
        for scope in affected {
            try? service.removeLayoutIntentChecked(scope: scope)
        }
        let visible = display.visibleFrame.cgRect
        let centered = CGRect(
            x: visible.midX - liveWindow.frame.width / 2,
            y: visible.midY - liveWindow.frame.height / 2,
            width: liveWindow.frame.width,
            height: liveWindow.frame.height
        ).integral
        let fresh = service.snapshot(followFocus: false)
        _ = service.applyCommandPlacement(
            CommandPlacement(restoring: [entry.id: centered], layoutScopes: affected),
            snapshot: fresh,
            cause: "switcher.summon",
            generation: generation,
            events: service.effectiveEvents
        )
        _ = service.focus(liveWindow)
        return WindowCommandResult(
            message: "switcher summon: window=\(entry.id.rawValue) stage=\(activeStageID.rawValue)",
            changed: true,
            outcome: .changed
        )
    }

    private func collectDrafts(snapshot: DaemonSnapshot, persisted: PersistentStageState) -> [Draft] {
        var drafts: [Draft] = []
        var seen = Set<WindowID>()
        let stageLabels = Self.stageLabels(in: persisted, liveWindowIDs: Set(snapshot.windows.map(\.window.id)))
        for scoped in snapshot.windows {
            guard let scope = scoped.scope else { continue }
            seen.insert(scoped.window.id)
            drafts.append(draft(window: scoped.window, scope: scope, snapshot: snapshot, persisted: persisted, stageLabels: stageLabels))
        }
        // Absente de l'écran n'est pas fermée : une fenêtre persistée reste listée si l'inventaire CG
        // confirme encore son pid (autre bureau, réduite, application cachée).
        let inventory = snapshot.existingWindowPIDs ?? [:]
        for scope in persisted.scopes {
            for stage in scope.stages {
                let stageScope = StageScope(displayID: scope.displayID, desktopID: scope.desktopID, stageID: stage.id)
                for member in stage.members where !seen.contains(member.windowID) {
                    guard let window = member.offscreenWindow(in: inventory) else { continue }
                    seen.insert(member.windowID)
                    drafts.append(draft(window: window, scope: stageScope, snapshot: snapshot, persisted: persisted, stageLabels: stageLabels))
                }
            }
        }
        return drafts
    }

    /// Même numérotation que le rail ; un nom généré ne révèle jamais un UUID interne.
    static func stageLabels(in state: PersistentStageState, liveWindowIDs: Set<WindowID>) -> [StageScope: String] {
        var labels: [StageScope: String] = [:]
        for scope in state.scopes {
            let order = StagePresentationOrder(scope: scope, liveWindowIDs: liveWindowIDs)
            for (index, stage) in order.visibleStages.enumerated() {
                let id = StageScope(displayID: scope.displayID, desktopID: scope.desktopID, stageID: stage.id)
                labels[id] = StagePresentationOrder.name(stage, position: index + 1)
            }
        }
        return labels
    }

    private func draft(window: WindowSnapshot, scope: StageScope, snapshot: DaemonSnapshot,
                       persisted: PersistentStageState, stageLabels: [StageScope: String]) -> Draft {
        Draft(
            window: window,
            scope: scope,
            displayName: snapshot.displays.first { $0.id == scope.displayID }?.name ?? "",
            desktopName: persisted.desktopLabels.first { $0.displayID == scope.displayID && $0.desktopID == scope.desktopID }?.label
                ?? tr("Bureau", "Desktop") + " \(scope.desktopID.rawValue)",
            stageName: stageLabels[scope] ?? ""
        )
    }

    /// Lecture AX seulement pour les fenêtres hors écran, un appel par application, hors MainActor.
    private func accessibilityStates(for drafts: [Draft]) async -> [WindowID: WindowSwitcherAXState] {
        let byPID = Dictionary(grouping: drafts.filter { !$0.window.isOnScreen }) { $0.window.pid }
        return await Self.loadAccessibilityStates(byPID: byPID.mapValues { Set($0.map(\.window.id)) }) { pid, ids in
            WindowSwitcherWindowAccess.states(pid: pid, windowIDs: ids)
        }
    }

    /// Fenêtre fermée que son application garde en mémoire (AlDente, réglages d'applications de barre
    /// des menus) : l'application répond sans la lister, elle n'est ni cachée ni réduite, et aucun
    /// bureau ne la porte. Une fenêtre d'un autre bureau garde son bureau ; sans réponse SkyLight,
    /// rien n'est écarté. O(k), k = fenêtres absentes de la liste AX.
    static func retiredWindows(
        _ states: [WindowID: WindowSwitcherAXState],
        withoutSpace: (Set<WindowID>) -> Set<WindowID>?
    ) -> Set<WindowID> {
        let unlisted = Set(states.lazy.filter { !$0.value.isListed && !$0.value.isHidden }.map(\.key))
        guard !unlisted.isEmpty else { return [] }
        return withoutSpace(unlisted)?.intersection(unlisted) ?? []
    }

    /// Requête SkyLight hors `@MainActor` (Lot J) ; évite tout appel bloquant si `unlisted` est vide.
    private static func retiredWindowsAsync(_ states: [WindowID: WindowSwitcherAXState]) async -> Set<WindowID> {
        let unlisted = Set(states.lazy.filter { !$0.value.isListed && !$0.value.isHidden }.map(\.key))
        guard !unlisted.isEmpty else { return [] }
        let probeTask = Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return Set<WindowID>() }
            return SpaceProbe.windowsWithoutSpace(unlisted)?.intersection(unlisted) ?? []
        }
        return await withTaskCancellationHandler {
            await probeTask.value
        } onCancel: {
            probeTask.cancel()
        }
    }

    /// Fenêtres retirées parmi des fenêtres vivantes absentes du relevé (SPEC-083), mêmes critères
    /// que le sélecteur. Une lecture AX par application, puis une requête SkyLight. O(k).
    static func retiredWindows(pids: [WindowID: Int32]) -> Set<WindowID> {
        var states: [WindowID: WindowSwitcherAXState] = [:]
        for (pid, ids) in Dictionary(grouping: pids.keys, by: { pids[$0] ?? 0 }) where pid > 0 {
            states.merge(WindowSwitcherWindowAccess.states(pid: pid, windowIDs: Set(ids))) { _, new in new }
        }
        return retiredWindows(states, withoutSpace: SpaceProbe.windowsWithoutSpace)
    }

    /// Toutes les applications sont consultées, avec au plus quatre lectures AX simultanées.
    /// Chaque pid n'est visité qu'une fois ; l'annulation empêche de lancer les suivants.
    static func loadAccessibilityStates(
        byPID: [Int32: Set<WindowID>],
        read: @escaping @Sendable (Int32, Set<WindowID>) -> [WindowID: WindowSwitcherAXState]
    ) async -> [WindowID: WindowSwitcherAXState] {
        await withTaskGroup(of: [WindowID: WindowSwitcherAXState].self) { group in
            var pending = byPID.keys.sorted().makeIterator()
            func enqueue(_ pid: Int32) {
                let ids = byPID[pid, default: []]
                group.addTask { read(pid, ids) }
            }
            for _ in 0..<min(4, byPID.count) {
                if let pid = pending.next() { enqueue(pid) }
            }
            var merged: [WindowID: WindowSwitcherAXState] = [:]
            while let part = await group.next() {
                merged.merge(part) { _, new in new }
                if !Task.isCancelled, let pid = pending.next() { enqueue(pid) }
            }
            return merged
        }
    }

    /// `systemFocusedID` prime s’il désigne une fenêtre du relevé ; sinon repli sur le relevé. O(n).
    func context(snapshot: DaemonSnapshot, systemFocusedID: WindowID? = nil) -> WindowSwitcherContext {
        let focusedID = systemFocusedID.flatMap { id in snapshot.windows.contains { $0.window.id == id } ? id : nil }
            ?? snapshot.focusedWindowID
        let focused = snapshot.windows.first { $0.window.id == focusedID }
        let scope = focused?.scope ?? snapshot.displays.lazy.compactMap { snapshot.state.activeScope(on: $0.id) }.first
        return WindowSwitcherContext(
            focusedWindowID: focusedID,
            displayID: scope?.displayID,
            desktopID: scope?.desktopID,
            stageID: scope?.stageID,
            bundleID: focused?.window.bundleID
        )
    }

    private func isStillOpen(_ entry: WindowSwitcherEntry, in snapshot: DaemonSnapshot) -> Bool {
        if snapshot.windows.contains(where: { $0.window.id == entry.id && $0.window.pid == entry.window.pid }) {
            return true
        }
        return snapshot.existingWindowPIDs?[entry.id] == entry.window.pid
    }

    private func report(_ outcome: WindowSwitcherAXOutcome, label: String) -> WindowCommandResult {
        switch outcome {
        case .performed:
            return WindowCommandResult(message: label, changed: true)
        case .targetMissing:
            return .failure("\(label): window not found")
        case .refused(let code):
            return .failure("\(label): refused (AXError \(code))")
        case .applicationRefused:
            return .failure("\(label): application refused")
        }
    }
}
