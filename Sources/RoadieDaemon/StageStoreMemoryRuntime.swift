import Foundation
import os
import RoadieStages

/// Cache mémoire autoritaire et écrivain asynchrone regroupé pour `StageStore` (Palier 3, Spec 177).
/// Élimine les pics de 200-440 ms de `FileLock` + encodage JSON synchrone sur `@MainActor`
/// lors des `stage switch`, tout en préservant l'intégrité atomique sur disque et la détection
/// immédiate de toute modification externe.
final class StageStoreMemoryRuntime: @unchecked Sendable {
    static let shared = StageStoreMemoryRuntime()
    static let flushDelay: TimeInterval = 0.05

    private struct Entry {
        var url: URL
        var state: PersistentStageState
        var diskStamp: [Int64]
        var memoryGeneration: Int64
        var dirty: Bool
        var corrupt: Bool
        var flushScheduled: Bool
    }

    private let lock = OSAllocatedUnfairLock(initialState: [String: Entry]())
    private let writerQueue = DispatchQueue(label: "com.roadie.stage-store.writer", qos: .utility)

    private init() {}

    func enable(for url: URL) {
        let key = url.standardizedFileURL.path
        let stamp = fileModificationStamp(key)
        let load = JSONPersistence.loadResult(PersistentStageState.self, from: url)
        let (initial, isCorrupt): (PersistentStageState, Bool) = switch load {
        case .loaded(let value): (value, false)
        case .missing: (PersistentStageState(), false)
        case .corrupt: (PersistentStageState(), true)
        }
        lock.withLock { entries in
            if entries[key] == nil {
                entries[key] = Entry(
                    url: url,
                    state: initial,
                    diskStamp: stamp,
                    memoryGeneration: 1,
                    dirty: false,
                    corrupt: isCorrupt,
                    flushScheduled: false
                )
            }
        }
    }

    func disable(for url: URL) {
        let key = url.standardizedFileURL.path
        flush(key: key)
        lock.withLock { _ = $0.removeValue(forKey: key) }
    }

    func effectiveStamp(for url: URL) -> [Int64] {
        let key = url.standardizedFileURL.path
        let disk = fileModificationStamp(key)
        return lock.withLock { entries in
            guard let entry = entries[key] else { return disk }
            return disk + [entry.memoryGeneration]
        }
    }

    func readIfEnabled(for url: URL) -> PersistentStageState? {
        let key = url.standardizedFileURL.path
        enum Action {
            case disabled
            case hit(PersistentStageState)
            case reload([Int64])
        }
        let action: Action = lock.withLock { entries in
            guard let entry = entries[key] else { return .disabled }
            if entry.dirty { return .hit(entry.state) }
            let disk = fileModificationStamp(key)
            if disk == entry.diskStamp { return .hit(entry.state) }
            return .reload(disk)
        }
        switch action {
        case .disabled:
            return nil
        case .hit(let state):
            return state
        case .reload(let disk):
            let load = JSONPersistence.loadResult(PersistentStageState.self, from: url)
            let (fresh, isCorrupt): (PersistentStageState, Bool) = switch load {
            case .loaded(let value): (value, false)
            case .missing: (PersistentStageState(), false)
            case .corrupt: (PersistentStageState(), true)
            }
            return lock.withLock { entries in
                guard var entry = entries[key] else { return fresh }
                if entry.dirty { return entry.state }
                entry.state = fresh
                entry.diskStamp = disk
                entry.corrupt = isCorrupt
                entry.memoryGeneration &+= 1
                entries[key] = entry
                return fresh
            }
        }
    }

    func mutateIfEnabled<R>(for url: URL, body: (inout PersistentStageState) throws -> R) rethrows -> R? {
        let key = url.standardizedFileURL.path
        guard lock.withLock({ $0[key] != nil }) else { return nil }
        let baseline = readIfEnabled(for: url) ?? PersistentStageState()
        let isCorrupt = lock.withLock { $0[key]?.corrupt == true }
        var working = baseline
        let result = try body(&working)
        guard !isCorrupt else { return result }
        let updated = working
        let shouldSchedule: Bool = lock.withLock { entries in
            guard var entry = entries[key] else { return false }
            guard updated != entry.state || entry.diskStamp == [-1] else { return false }
            entry.state = updated
            entry.dirty = true
            entry.memoryGeneration &+= 1
            let schedule = !entry.flushScheduled
            entry.flushScheduled = true
            entries[key] = entry
            return schedule
        }
        if shouldSchedule {
            scheduleFlush(key: key)
        }
        return result
    }

    func mutateCheckedIfEnabled<R>(for url: URL, body: (inout PersistentStageState) throws -> R) throws -> R? {
        let key = url.standardizedFileURL.path
        guard lock.withLock({ $0[key] != nil }) else { return nil }
        _ = readIfEnabled(for: url)
        let isCorrupt = lock.withLock { $0[key]?.corrupt == true }
        if isCorrupt {
            throw JSONPersistence.PersistenceError(description: "stages: file is corrupt")
        }
        return try mutateIfEnabled(for: url, body: body)
    }

    func flushAll() {
        let keys = lock.withLock { Array($0.keys) }
        for key in keys {
            flush(key: key)
        }
    }

    private func scheduleFlush(key: String) {
        writerQueue.asyncAfter(deadline: .now() + Self.flushDelay) { [weak self] in
            self?.writeSnapshotOnQueue(key: key)
        }
    }

    private func flush(key: String) {
        writerQueue.sync {
            writeSnapshotOnQueue(key: key)
        }
    }

    private func writeSnapshotOnQueue(key: String) {
        let pending: (url: URL, state: PersistentStageState, generation: Int64)? = lock.withLock { entries in
            guard var entry = entries[key] else { return nil }
            entry.flushScheduled = false
            entries[key] = entry
            guard entry.dirty, !entry.corrupt else { return nil }
            return (entry.url, entry.state, entry.memoryGeneration)
        }
        guard let pending else { return }
        do {
            try JSONPersistence.writeThrowing(pending.state, to: pending.url)
            let stamp = fileModificationStamp(key)
            lock.withLock { entries in
                guard var entry = entries[key] else { return }
                entry.diskStamp = stamp
                if entry.memoryGeneration == pending.generation {
                    entry.dirty = false
                } else if !entry.flushScheduled {
                    entry.flushScheduled = true
                    scheduleFlush(key: key)
                }
                entries[key] = entry
            }
        } catch {
            fputs("roadie: async stages write failed: \(error)\n", stderr)
        }
    }
}
