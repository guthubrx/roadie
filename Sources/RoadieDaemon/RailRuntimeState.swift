import Foundation
import os
import RoadieCore

public struct RailRuntimeState: Equatable, Codable, Sendable {
    public var visibleWidths: [String: Double]
    public var isPinned: Bool
    public var stageLabelsVisibleUntil: Double?

    public init(
        visibleWidths: [String: Double] = [:],
        isPinned: Bool = false,
        stageLabelsVisibleUntil: Double? = nil
    ) {
        self.visibleWidths = visibleWidths
        self.isPinned = isPinned
        self.stageLabelsVisibleUntil = stageLabelsVisibleUntil
    }

    enum CodingKeys: String, CodingKey {
        case visibleWidths
        case isPinned
        case stageLabelsVisibleUntil
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        visibleWidths = try container.decodeIfPresent([String: Double].self, forKey: .visibleWidths) ?? [:]
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        stageLabelsVisibleUntil = try container.decodeIfPresent(Double.self, forKey: .stageLabelsVisibleUntil)
    }
}

public struct RailRuntimeStateStore: Sendable {
    private let url: URL

    public init(path: String = "~/.local/state/roadies/rail.json") {
        self.url = URL(fileURLWithPath: NSString(string: path).expandingTildeInPath)
    }

    /// Lecture sans verrou avec cache indexé par date de modification / taille (`stat`),
    /// évitant d'ouvrir et décoder `rail.json` sur disque à chaque appel `outerGaps`.
    public func load() -> RailRuntimeState {
        let stamp = fileModificationStamp(url.path)
        if let cached = RailRuntimeStateCache.shared.state(for: url.path, stamp: stamp) {
            return cached
        }
        let loaded = JSONPersistence.load(RailRuntimeState.self, from: url, default: RailRuntimeState())
        RailRuntimeStateCache.shared.store(loaded, for: url.path, stamp: stamp)
        return loaded
    }

    public func save(_ state: RailRuntimeState) {
        _ = mutate { $0 = state }
    }

    public func setVisibleWidth(_ width: Double, for displayID: DisplayID) {
        _ = mutate { $0.visibleWidths[displayID.rawValue] = width }
    }

    @discardableResult
    public func setPinned(_ pinned: Bool) -> RailRuntimeState? {
        mutate { state in
            state.isPinned = pinned
            return state
        }
    }

    @discardableResult
    public func togglePinned() -> RailRuntimeState? {
        mutate { state in
            state.isPinned.toggle()
            return state
        }
    }

    @discardableResult
    public func showStageLabels(for seconds: Double, now: Date = Date()) -> RailRuntimeState? {
        mutate { state in
            state.stageLabelsVisibleUntil = seconds > 0 ? now.addingTimeInterval(seconds).timeIntervalSince1970 : nil
            return state
        }
    }

    @discardableResult
    public func hideStageLabels() -> RailRuntimeState? {
        mutate { state in
            state.stageLabelsVisibleUntil = 0
            return state
        }
    }

    /// Transaction exclusive entre processus (rail, CLI, daemon) : SPEC-016 FR-013.
    /// nil si l'état n'a pas pu être écrit (verrou, fichier illisible, écriture) : l'appelant
    /// n'annonce pas un succès perdu (REL-021). L'erreur part sur stderr.
    private func mutate<R>(_ body: (inout RailRuntimeState) -> R) -> R? {
        do {
            var latestState: RailRuntimeState?
            let result = try JSONPersistence.mutateChecked(RailRuntimeState.self, at: url, default: RailRuntimeState(), label: "rail runtime state") { state in
                let value = body(&state)
                latestState = state
                return value
            }
            if let latestState {
                RailRuntimeStateCache.shared.store(latestState, for: url.path, stamp: fileModificationStamp(url.path))
            } else {
                RailRuntimeStateCache.shared.invalidate(path: url.path)
            }
            return result
        } catch {
            fputs("roadie: \(error)\n", stderr)
            return nil
        }
    }
}

/// Cache mémoire de `RailRuntimeState` par chemin, invalidé dès que `stat` change ou après écriture.
private final class RailRuntimeStateCache: Sendable {
    private struct Entry: Sendable {
        var stamp: [Int64]
        var state: RailRuntimeState
    }

    static let shared = RailRuntimeStateCache()
    private let entries = OSAllocatedUnfairLock(initialState: [String: Entry]())

    func state(for path: String, stamp: [Int64]) -> RailRuntimeState? {
        entries.withLock { $0[path].flatMap { $0.stamp == stamp ? $0.state : nil } }
    }

    func store(_ state: RailRuntimeState, for path: String, stamp: [Int64]) {
        entries.withLock { $0[path] = Entry(stamp: stamp, state: state) }
    }

    func invalidate(path: String) {
        entries.withLock { _ = $0.removeValue(forKey: path) }
    }
}
