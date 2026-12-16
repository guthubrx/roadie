import CoreGraphics
import Foundation
import os
import RoadieCore

/// Refus d'une même cible répété d'une génération à l'autre (SPEC-068) : une fenêtre à taille
/// imposée, par exemple au format verrouillé, répond toujours le même cadre.
public struct LastingRefusal: Sendable, Equatable {
    public var requested: CGRect
    public var answered: CGRect
    /// Générations consécutives où l'application a répondu ce cadre à cette cible.
    public var generations: Int
    public var lastGeneration: UInt64
}

/// Dernière écriture AX de Roadie sur une fenêtre (SPEC-017 R6, A2, A4, A13, A14).
public struct WrittenFrame: Sendable, Equatable {
    public var requested: CGRect
    public var readBack: CGRect?
    /// Frame acceptée pour la génération courante (refus confirmé, réponse de l'application).
    public var accepted: CGRect?
    public var writtenAt: Date
    /// Génération de placement globale et monotone de la dernière écriture (A13).
    public var generation: UInt64
    /// Écritures faites dans `generation` (budget A13).
    public var writesInGeneration: Int
    /// Seconde observation réelle d'un refus de taille (A14) ; nil tant qu'il est en attente.
    public var refusalConfirmedAt: Date?
    /// Codes AX bruts des phases atteintes par cette tentative, sans lecture supplémentaire.
    public var axResultCodes: [String: Int32]?
    /// Booléen AXFullScreen frais avant l'écriture ; nil si cet attribut était illisible ou absent.
    public var nativeFullscreenReading: Bool?
    /// Conservé d'une génération à l'autre, contrairement à `accepted` (SPEC-068).
    public var lastingRefusal: LastingRefusal?

    /// Refus en attente : la frame relue s'écarte de la frame demandée.
    public var hasRefusal: Bool {
        readBack.map { !WrittenFrameRegistry.matches($0, requested) } ?? false
    }
}

/// Dernier résultat final, indépendant du budget d'écritures et des échos intermédiaires.
public struct PlacementObservation: Sendable {
    public enum Trigger: Sendable {
        case direct, stage, desktop, display, layout, restore, parking, zoom, pin, retry, repair
    }
    public enum Failure: String, Sendable {
        case unavailable = "ax_window_unavailable"
        case quarantined = "ax_app_quarantined"
        case fullscreen = "native_fullscreen"
        case write = "ax_write_or_readback_failed"
        case budget = "placement_budget"
        case unknown = "unknown"
    }

    let pid: Int32
    let bundleID: String
    public let generation: UInt64
    public let date: Date
    public let trigger: Trigger
    public let ruleID: String?
    public let requested: CGRect
    public let actual: CGRect?
    public let failure: Failure?
    public let attempts: Int
}

/// Mémoire des frames écrites, partagée par le processus et placée au point unique d'écriture
/// AX. Elle distingue l'écho de nos placements, la réponse de l'application et le changement
/// externe. Verrou interne : lue depuis le callback AX et depuis la passe de disposition.
public final class WrittenFrameRegistry: @unchecked Sendable {
    public static let shared = WrittenFrameRegistry()

    private static let echoWindow: TimeInterval = LayoutTolerance.echoWindow
    private static let historyWindow: TimeInterval = 1.5
    private static let historyLimit = 32

    public enum Classification: Equatable { case echo, appResponse, external }

    private let lock = NSLock()
    private var entries: [UInt32: WrittenFrame] = [:]
    private struct RecentFrame {
        var frame: CGRect
        var recordedAt: Date
        var generation: UInt64
    }
    private var history: [UInt32: [RecentFrame]] = [:]

    private var observations: [UInt32: PlacementObservation] = [:]

    public init() {}

    /// Une tentative sans élément AX ne consomme aucun budget mais reste explicable.
    func observe(_ update: WindowFrameUpdate, generation: UInt64, actual: CGRect?,
                 failure: PlacementObservation.Failure, at date: Date, isCurrent: @Sendable () -> Bool) {
        guard !update.isIntermediateAnimationFrame else { return }
        let window = update.window, id = window.id.rawValue
        lock.withLock {
            guard isCurrent() else { return }
            let previous = observations[id]
            let retry = previous.flatMap { old -> PlacementObservation? in
                guard window.matchesOwner(bundleID: old.bundleID, pid: old.pid),
                      old.failure != nil, old.requested == update.frame,
                      old.generation == generation || update.trigger == .retry,
                      (0...10).contains(date.timeIntervalSince(old.date)) else { return nil }
                return old
            }
            if previous == nil, observations.count >= 512,
               let oldest = observations.min(by: { $0.value.date < $1.value.date })?.key {
                observations[oldest] = nil
            }
            observations[id] = PlacementObservation(
                pid: window.pid, bundleID: window.bundleID, generation: generation, date: date,
                trigger: update.trigger, ruleID: update.ruleID ?? retry?.ruleID,
                requested: update.frame, actual: actual, failure: actual == nil ? failure : nil,
                attempts: (retry?.attempts ?? 0) + 1)
        }
    }

    public func lastPlacement(for window: WindowSnapshot) -> PlacementObservation? {
        lock.withLock {
            guard let observation = observations[window.id.rawValue],
                  window.matchesOwner(bundleID: observation.bundleID, pid: observation.pid) else { return nil }
            return observation
        }
    }

    /// Enregistre une écriture. Une nouvelle génération repart à une écriture et efface la frame
    /// acceptée ; la même génération incrémente le compteur. Chaque écriture attend sa propre
    /// confirmation de refus. L'historique reste séparé du budget. O(1), borne de 32 cadres.
    public func record(
        windowID: UInt32, requested: CGRect, readBack: CGRect?, generation: UInt64, at date: Date,
        axResultCodes: [String: Int32]? = nil, nativeFullscreenReading: Bool? = nil,
        isCurrent: @Sendable () -> Bool = { true }
    ) {
        lock.withLock {
            guard isCurrent() else { return }
            var entry = WrittenFrame(
                requested: requested, readBack: readBack, accepted: nil, writtenAt: date,
                generation: generation, writesInGeneration: 1, refusalConfirmedAt: nil,
                axResultCodes: axResultCodes, nativeFullscreenReading: nativeFullscreenReading
            )
            if let previous = entries[windowID] {
                // Conservé même si la relecture rejoint la cible : une application peut l'accepter un
                // instant puis revenir d'elle-même à sa taille (émulateur Android). Seule une réponse
                // qui garde la cible l'efface (`accept`).
                entry.lastingRefusal = previous.lastingRefusal
                if previous.generation == generation {
                    entry.accepted = previous.accepted
                    entry.writesInGeneration = previous.writesInGeneration + 1
                }
            }
            entries[windowID] = entry
            remember(windowID: windowID, frames: deduplicatedFrames(requested, readBack), generation: generation, at: date)
        }
    }

    /// Mémorise uniquement l'historique d'écho d'une image intermédiaire d'animation (Lot F), sans
    /// toucher à l'entrée courante, ni au budget, ni au refus de la génération. Les notifications AX
    /// ou lectures WindowServer retardées d'une image sont ainsi absorbées comme `.echo` et jamais
    /// prises pour une `app_response` ni un refus durable. O(1).
    public func recordIntermediateEcho(
        windowID: UInt32, requested: CGRect, readBack: CGRect?, at date: Date,
        isCurrent: @Sendable () -> Bool = { true }
    ) {
        lock.withLock {
            guard isCurrent() else { return }
            remember(
                windowID: windowID,
                frames: deduplicatedFrames(requested, readBack),
                generation: PlacementGeneration.outsideBudget,
                at: date
            )
        }
    }

    private func deduplicatedFrames(_ requested: CGRect, _ readBack: CGRect?) -> [CGRect] {
        guard let readBack, !Self.matches(requested, readBack) else { return [requested] }
        return [requested, readBack]
    }

    /// Accepte une frame pour la génération courante de la fenêtre. Sans écriture connue : sans effet. O(1).
    public func accept(windowID: UInt32, frame: CGRect, at date: Date = Date()) {
        lock.withLock {
            guard let entry = entries[windowID] else { return }
            entries[windowID]?.accepted = frame
            if Self.matches(frame, entry.requested) {
                entries[windowID]?.lastingRefusal = nil
            } else if var lasting = entry.lastingRefusal, Self.matches(lasting.requested, entry.requested),
                      Self.matches(lasting.answered, frame) {
                if lasting.lastGeneration != entry.generation {
                    lasting.generations += 1
                    lasting.lastGeneration = entry.generation
                }
                entries[windowID]?.lastingRefusal = lasting
            } else {
                entries[windowID]?.lastingRefusal = LastingRefusal(requested: entry.requested, answered: frame,
                                                                   generations: 1, lastGeneration: entry.generation)
            }
            remember(windowID: windowID, frames: [frame], generation: entry.generation, at: date)
        }
    }

    public func entry(for windowID: UInt32) -> WrittenFrame? {
        lock.withLock { entries[windowID] }
    }

    /// Vrai si l'application a déjà répondu ce cadre à cette même cible sur deux générations au
    /// moins : redemander la cible ferait seulement osciller la fenêtre. Une cible ou un cadre
    /// observé différents relancent l'écriture. O(1).
    public func refusesLastingly(windowID: UInt32, target: CGRect, observed: CGRect) -> Bool {
        guard let lasting = entry(for: windowID)?.lastingRefusal, lasting.generations >= 2 else { return false }
        return Self.matches(lasting.requested, target) && Self.matches(lasting.answered, observed)
    }

    /// Budget A13 épuisé : `writeBudgetPerGeneration` tentatives déjà inscrites pour cette fenêtre
    /// dans `generation`. Contrôlé au point commun d'écriture (T213). O(1).
    public func isOverBudget(windowID: UInt32, generation: UInt64) -> Bool {
        guard generation != PlacementGeneration.outsideBudget,
              let entry = entry(for: windowID), entry.generation == generation
        else { return false }
        return entry.writesInGeneration >= LayoutTolerance.writeBudgetPerGeneration
    }

    public func forget(windowID: UInt32) {
        lock.withLock {
            observations[windowID] = nil
            entries[windowID] = nil
            history[windowID] = nil
        }
    }

    /// Seconde observation réelle (notification AX ou relecture AX fraîche, jamais le snapshot
    /// republié) d'une fenêtre dont le refus est en attente (A14). Si elle reproduit la frame
    /// relue, le refus est confirmé ; si elle rejoint la frame demandée, le refus disparaît.
    /// Fournir `generation` si la lecture a démarré avant un possible changement d'écriture.
    /// Les notifications AX passent par `consumeEcho`, qui écarte les anciens échos ambigus.
    /// Retourne vrai si le refus vient d'être confirmé. O(1).
    @discardableResult
    public func confirmRefusal(windowID: UInt32, observed: CGRect, at date: Date, generation: UInt64? = nil) -> Bool {
        lock.withLock {
            guard generation == nil || entries[windowID]?.generation == generation else { return false }
            return confirmRefusalLocked(windowID: windowID, observed: observed, at: date)
        }
    }

    /// Vrai si `frame` correspond à une image intermédiaire d'animation récemment écrite par Roadie
    /// pour cette fenêtre (`PlacementGeneration.outsideBudget`). Un cadre intermédiaire d'animation
    /// relue en retard ne prouve jamais une taille minimale intrinsèque de l'application. O(1).
    public func matchesRecentIntermediate(windowID: UInt32, frame: CGRect, now: Date) -> Bool {
        lock.withLock {
            pruneHistory(windowID: windowID, now: now)
            return (history[windowID] ?? []).contains {
                $0.generation == PlacementGeneration.outsideBudget && Self.matches($0.frame, frame)
            }
        }
    }

    private func confirmRefusalLocked(windowID: UInt32, observed: CGRect, at date: Date) -> Bool {
        guard let entry = entries[windowID], entry.hasRefusal, entry.refusalConfirmedAt == nil,
              let readBack = entry.readBack, date >= entry.writtenAt
        else { return false }
        if Self.matches(observed, entry.requested) {
            entries[windowID]?.readBack = observed
            return false
        }
        guard Self.matches(observed, readBack) else { return false }
        pruneHistory(windowID: windowID, now: date)
        if (history[windowID] ?? []).contains(where: {
            $0.generation == PlacementGeneration.outsideBudget && Self.matches($0.frame, readBack)
        }) {
            return false
        }
        entries[windowID]?.refusalConfirmedAt = date
        return true
    }

    /// Fenêtres dont le refus écrit attend sa seconde observation, triées. O(n log n).
    public func pendingRefusals() -> [UInt32] {
        lock.withLock {
            entries.filter { $0.value.hasRefusal && $0.value.refusalConfirmedAt == nil }.keys.sorted()
        }
    }

    /// Classe une frame observée (A4, étapes 2 à 4 ; la session de geste est tenue ailleurs) :
    /// - écho : dernière écriture (compatibilité), ou cadre historique de moins de 1,5 s ;
    /// - réponse de l'application : différente, moins de `echoWindow` après l'écriture ;
    /// - changement externe : sinon, ou sans écriture connue. O(1).
    public func classify(windowID: UInt32, observed: CGRect, now: Date) -> Classification {
        lock.withLock {
            pruneHistory(windowID: windowID, now: now)
            return classifyLocked(windowID: windowID, observed: observed, now: now)
        }
    }

    /// Absorbe un écho AX et confirme seulement une relecture attribuable à l'écriture courante.
    /// Le même verrou protège classement et confirmation contre une écriture concurrente.
    /// Un cadre ambigu entre générations attend une vraie relecture AX via `confirmRefusal`.
    /// O(1), au plus 32 cadres parcourus. Ne pas appeler pendant un appui souris.
    @discardableResult
    public func consumeEcho(windowID: UInt32, observed: CGRect, now: Date) -> Bool {
        lock.withLock {
            pruneHistory(windowID: windowID, now: now)
            guard classifyLocked(windowID: windowID, observed: observed, now: now) == .echo else { return false }
            if let entry = entries[windowID],
               !(history[windowID] ?? []).contains(where: {
                   $0.generation != entry.generation && Self.matches($0.frame, observed)
               }) {
                _ = confirmRefusalLocked(windowID: windowID, observed: observed, at: now)
            }
            return true
        }
    }

    private func classifyLocked(windowID: UInt32, observed: CGRect, now: Date) -> Classification {
        if (history[windowID] ?? []).contains(where: { Self.matches($0.frame, observed) }) { return .echo }
        guard let entry = entries[windowID] else { return .external }
        let known = [entry.requested, entry.readBack, entry.accepted].compactMap { $0 }
        if known.contains(where: { Self.matches($0, observed) }) { return .echo }
        // SPEC-062 : écriture sans relecture (délai AX dépassé −25204, fenêtre illisible) : l’application
        // n’a pas répondu, la frame observée n’est pas sa réponse. Écart à reprendre, pas à accepter.
        guard entry.readBack != nil else { return .external }
        return now.timeIntervalSince(entry.writtenAt) < Self.echoWindow ? .appResponse : .external
    }

    /// Appelées sous verrou. Les observations d'échos ne renouvellent jamais leur échéance.
    private func pruneHistory(windowID: UInt32, now: Date) {
        guard var recent = history[windowID] else { return }
        recent.removeAll {
            let age = now.timeIntervalSince($0.recordedAt)
            return age < 0 || age >= Self.historyWindow
        }
        history[windowID] = recent.isEmpty ? nil : recent
    }

    private func remember(windowID: UInt32, frames: [CGRect], generation: UInt64, at date: Date) {
        pruneHistory(windowID: windowID, now: date)
        var recent = history[windowID] ?? []
        for frame in frames {
            recent.append(RecentFrame(frame: frame, recordedAt: date, generation: generation))
        }
        if recent.count > Self.historyLimit { recent.removeFirst(recent.count - Self.historyLimit) }
        history[windowID] = recent
    }

    /// Égalité de deux frames à `LayoutTolerance.frameMatch` près sur chaque composante.
    static func matches(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        let tolerance = LayoutTolerance.frameMatch
        return abs(lhs.minX - rhs.minX) <= tolerance
            && abs(lhs.minY - rhs.minY) <= tolerance
            && abs(lhs.width - rhs.width) <= tolerance
            && abs(lhs.height - rhs.height) <= tolerance
    }
}

/// Génération de placement globale et monotone (A13). Une génération s'ouvre à chaque intention
/// externe (événement, commande, bascule, geste) ; une correction interne garde la génération en cours.
public final class PlacementGeneration: Sendable {
    public static let shared = PlacementGeneration()
    /// Génération des écritures hors budget (T222, A3) : réparation des modes sans arbre
    /// (`bsp`, `masterStack` : recalage, voisines, tailles minimales, isolement), qui n'ont pas la
    /// garantie d'une passe. Jamais rendue par `next()` ; inscrite au registre comme une autre.
    public static let outsideBudget = UInt64.max
    private let value = OSAllocatedUnfairLock<UInt64>(initialState: 0)

    public init() {}

    /// Ouvre une nouvelle génération et la renvoie. O(1).
    @discardableResult
    public func next() -> UInt64 { value.withLock { $0 &+= 1; return $0 } }

    /// Génération en cours (0 si aucune n'a été ouverte). O(1).
    public var current: UInt64 { value.withLock { $0 } }
}
