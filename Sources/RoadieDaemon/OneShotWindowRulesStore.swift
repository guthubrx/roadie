import Foundation
import os
import RoadieAX
import RoadieCore

/// Règle ponctuelle éphémère en mémoire (consommation unique + TTL) pour placer silencieusement
/// une fenêtre dès sa création (ex. lancement Chrome/Playwright dans une stage inactive sans flash
/// ni vol de focus). Zéro écriture sur `roadies.toml`, zéro timer.
public struct OneShotWindowRule: Codable, Equatable, Sendable {
    public let id: String
    public let app: String?
    public let bundleID: String?
    public let titlePrefix: String?
    public let commandRegex: String?
    public let pid: Int32?
    public let display: String?
    public let desktop: String?
    public let stage: String?
    public let stagePosition: Int?
    public let follow: Bool
    /// Fenêtre et écran focalisés au moment où `rules add-once --no-follow` a été armé,
    /// afin de restituer exactement le focus utilisateur sans dépendre de l'historique seul.
    public let returnFocusWindowID: WindowID?
    public let returnDisplayID: String?
    public let createdAt: Date
    public let expiresAt: Date

    public init(
        id: String = "once-\(UUID().uuidString.prefix(8).lowercased())",
        app: String? = nil,
        bundleID: String? = nil,
        titlePrefix: String? = nil,
        commandRegex: String? = nil,
        pid: Int32? = nil,
        display: String? = nil,
        desktop: String? = nil,
        stage: String? = nil,
        stagePosition: Int? = nil,
        follow: Bool = false,
        returnFocusWindowID: WindowID? = nil,
        returnDisplayID: String? = nil,
        createdAt: Date = Date(),
        ttlSeconds: TimeInterval = 30
    ) {
        self.id = id
        self.app = Self.cleaned(app)
        self.bundleID = Self.cleaned(bundleID)
        self.titlePrefix = Self.cleaned(titlePrefix)
        self.commandRegex = Self.cleaned(commandRegex)
        self.pid = pid.flatMap { $0 > 0 ? $0 : nil }
        self.display = Self.cleaned(display)
        self.desktop = Self.cleaned(desktop)
        self.stage = Self.cleaned(stage)
        self.stagePosition = stagePosition.flatMap { $0 > 0 ? $0 : nil }
        self.follow = follow
        self.returnFocusWindowID = returnFocusWindowID
        self.returnDisplayID = Self.cleaned(returnDisplayID)
        self.createdAt = createdAt
        let clampedTTL = min(600, max(1, ttlSeconds))
        self.expiresAt = createdAt.addingTimeInterval(clampedTTL)
    }

    private static func cleaned(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Au moins un critère de correspondance et une destination doivent être présents.
    /// Si `commandRegex` est fourni, l'expression régulière doit être syntaxiquement valide.
    public var isValid: Bool {
        let hasMatcher = app != nil || bundleID != nil || titlePrefix != nil || commandRegex != nil || pid != nil
        let hasDestination = display != nil || desktop != nil || stage != nil || stagePosition != nil
        guard hasMatcher && hasDestination else { return false }
        if let commandRegex {
            return (try? NSRegularExpression(pattern: commandRegex)) != nil
        }
        return true
    }

    public func isExpired(at now: Date) -> Bool {
        expiresAt <= now
    }

    /// Vérifie si `window` correspond à tous les filtres actifs de la règle. O(1) hors cache regex/argv.
    public func matches(
        _ window: WindowSnapshot,
        commandLineResolver: (pid_t) -> String = LiveSystemSnapshotProvider.resolveProcessCommandLine(pid:)
    ) -> Bool {
        guard isValid else { return false }
        if let pid, window.pid != pid {
            return false
        }
        let effectiveBundleID: String
        if !window.bundleID.isEmpty {
            effectiveBundleID = window.bundleID
        } else if (app != nil || bundleID != nil), window.pid > 0 {
            effectiveBundleID = LiveSystemSnapshotProvider.resolveBundleIdentifier(pid: window.pid)
        } else {
            effectiveBundleID = ""
        }
        if let app {
            let appMatches = window.appName.caseInsensitiveCompare(app) == .orderedSame
                || effectiveBundleID.caseInsensitiveCompare(app) == .orderedSame
            if !appMatches { return false }
        }
        if let bundleID, effectiveBundleID.caseInsensitiveCompare(bundleID) != .orderedSame {
            return false
        }
        if let titlePrefix {
            let normalizedTitle = window.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let normalizedPrefix = titlePrefix.lowercased()
            if !normalizedTitle.hasPrefix(normalizedPrefix) {
                return false
            }
        }
        if let commandRegex {
            let commandLine = commandLineResolver(window.pid)
            if !WindowRuleMatcher.matchesRegex(commandRegex, candidate: commandLine) {
                return false
            }
        }
        return true
    }
}

/// Registre thread-safe des règles ponctuelles (`roadie rules add-once`) vivant dans le daemon.
/// Purgé paresseusement à chaque lecture/ajout/correspondance (0 timer en arrière-plan).
public final class OneShotWindowRulesStore: @unchecked Sendable {
    public static let shared = OneShotWindowRulesStore()

    private let state = OSAllocatedUnfairLock<[OneShotWindowRule]>(initialState: [])

    public init() {}

    @discardableResult
    public func add(_ rule: OneShotWindowRule, now: Date = Date()) -> Bool {
        guard rule.isValid, !rule.isExpired(at: now) else { return false }
        state.withLock { rules in
            rules.removeAll { $0.isExpired(at: now) || $0.id == rule.id }
            rules.append(rule)
        }
        return true
    }

    public func list(now: Date = Date()) -> [OneShotWindowRule] {
        state.withLock { rules in
            rules.removeAll { $0.isExpired(at: now) }
            return rules
        }
    }

    public var hasActiveRules: Bool {
        !list().isEmpty
    }

    @discardableResult
    public func clear(id: String? = nil) -> Int {
        state.withLock { rules in
            let before = rules.count
            if let id {
                rules.removeAll { $0.id == id }
            } else {
                rules.removeAll()
            }
            return before - rules.count
        }
    }

    /// Retourne toutes les règles ponctuelles actives qui matchent `window` dans l'ordre FIFO,
    /// sans encore les consommer : si la première est différée (ex. écran débranché), l'appelant
    /// peut évaluer les suivantes sans blocage en tête de file.
    public func matchingRules(
        for window: WindowSnapshot,
        now: Date = Date(),
        commandLineResolver: (pid_t) -> String = LiveSystemSnapshotProvider.resolveProcessCommandLine(pid:)
    ) -> [OneShotWindowRule] {
        let active = state.withLock { rules -> [OneShotWindowRule] in
            rules.removeAll { $0.isExpired(at: now) }
            return rules
        }
        return active.filter { $0.matches(window, commandLineResolver: commandLineResolver) }
    }

    /// Cherche la première règle ponctuelle active qui matche `window` sans encore la consommer
    /// (permet de différer si l'écran cible est momentanément indisponible).
    public func peekMatch(for window: WindowSnapshot, now: Date = Date()) -> OneShotWindowRule? {
        matchingRules(for: window, now: now).first
    }

    /// Consomme atomiquement la règle `id` après application réussie.
    @discardableResult
    public func consume(id: String, now: Date = Date()) -> OneShotWindowRule? {
        state.withLock { rules in
            rules.removeAll { $0.isExpired(at: now) }
            guard let index = rules.firstIndex(where: { $0.id == id }) else { return nil }
            return rules.remove(at: index)
        }
    }
}
