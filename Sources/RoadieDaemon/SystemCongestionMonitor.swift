import Darwin
import Foundation
import os

/// Détecteur léger de congestion système (Palier 1, Spec 177) : suit en O(1) les durées
/// d'observation AX, d'écriture AX et la charge CPU (`getloadavg` mis en cache 2 s).
/// Quand la machine est congestionnée, Roadie bascule automatiquement en mode dégradé doux
/// (placement final en 1 écriture sans trames intermédiaires 120 Hz, pas de capture de scène,
/// report des rafraîchissements périodiques de vignettes déjà en cache) et rétablit tout dès
/// que la charge redescend.
public final class SystemCongestionMonitor: @unchecked Sendable {
    public static let shared = SystemCongestionMonitor()

    public static let observationThresholdMs: Double = 150
    public static let axWriteThresholdMs: Double = 80
    public static let loadPerCoreThreshold: Double = 1.5
    public static let congestionHoldSeconds: TimeInterval = 3.0
    public static let loadSampleInterval: TimeInterval = 2.0

    private struct State {
        var congestedUntil: Date = .distantPast
        var lastLoadSampleAt: Date = .distantPast
        var cachedLoadRatio: Double = 0
        var lastObservationMs: Double = 0
        var lastAXWriteMs: Double = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let clock: @Sendable () -> Date
    private let loadRatioProvider: @Sendable () -> Double

    public init(
        clock: @escaping @Sendable () -> Date = { Date() },
        loadRatioProvider: @escaping @Sendable () -> Double = SystemCongestionMonitor.systemLoadRatio
    ) {
        self.clock = clock
        self.loadRatioProvider = loadRatioProvider
    }

    public static func systemLoadRatio() -> Double {
        var averages = [Double](repeating: 0, count: 1)
        guard getloadavg(&averages, 1) == 1 else { return 0 }
        let cores = max(1, ProcessInfo.processInfo.activeProcessorCount)
        return averages[0] / Double(cores)
    }

    public func recordObservation(durationMs: Double) {
        let now = clock()
        state.withLock { s in
            s.lastObservationMs = durationMs
            if durationMs >= Self.observationThresholdMs {
                s.congestedUntil = max(s.congestedUntil, now.addingTimeInterval(Self.congestionHoldSeconds))
            }
        }
    }

    public func recordAXWrite(durationMs: Double) {
        let now = clock()
        state.withLock { s in
            s.lastAXWriteMs = durationMs
            if durationMs >= Self.axWriteThresholdMs {
                s.congestedUntil = max(s.congestedUntil, now.addingTimeInterval(Self.congestionHoldSeconds))
            }
        }
    }

    /// Vrai lorsque la machine ou les IPC AX montrent une congestion active. O(1) amorti.
    public var isCongested: Bool {
        let now = clock()
        let needsSample = state.withLock { s -> Bool in
            now.timeIntervalSince(s.lastLoadSampleAt) >= Self.loadSampleInterval
        }
        if needsSample {
            let ratio = loadRatioProvider()
            state.withLock { s in
                s.lastLoadSampleAt = now
                s.cachedLoadRatio = ratio
                if ratio >= Self.loadPerCoreThreshold {
                    s.congestedUntil = max(s.congestedUntil, now.addingTimeInterval(Self.congestionHoldSeconds))
                }
            }
        }
        return state.withLock { s in
            now < s.congestedUntil || s.cachedLoadRatio >= Self.loadPerCoreThreshold
        }
    }

    public var currentLoadRatio: Double {
        _ = isCongested
        return state.withLock { $0.cachedLoadRatio }
    }

    public func reset() {
        state.withLock { $0 = State() }
    }
}
