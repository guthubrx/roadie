import Foundation

/// Configuration de l'accès agents IA en lecture/vision (`[agent]`, Spec 173).
/// Par défaut activé sans surcoût au repos (0 timer, 0 capture, 0 Mo en mémoire tant qu'aucune
/// commande `roadie agent …` n'est appelée). Liste noire stricte intégrée et non contournable pour
/// les gestionnaires de mots de passe, complétée par `blocked_bundles`.
public struct AgentConfig: Equatable, Codable, Sendable {
    /// Liste noire intégrée, toujours appliquée même si `blocked_bundles` est vide.
    public static let builtInBlockedBundles: [String] = [
        "org.keepassxc.keepassxc",
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.agilebits.onepassword-osx",
        "com.bitwarden.desktop",
        "com.apple.keychainaccess",
        "com.apple.passwords",
        "com.lastpass.LastPass",
        "com.dashlane.Dashlane",
        "io.enpass.Enpass",
        "com.nordpass.macos",
        "com.outercorner.secrets",
    ]

    /// Noms d'applications sensibles bloqués en filet de sécurité si le bundle ID manque.
    public static let builtInBlockedAppNames: [String] = [
        "keepassxc",
        "1password",
        "bitwarden",
        "keychain access",
        "trousseau d'accès",
        "trousseau d’accès",
        "passwords",
        "mots de passe",
        "lastpass",
        "dashlane",
        "enpass",
        "nordpass",
        "secrets",
    ]

    public var enabled: Bool
    public var blockedBundles: [String]

    public init(
        enabled: Bool = true,
        blockedBundles: [String] = []
    ) {
        self.enabled = enabled
        self.blockedBundles = blockedBundles
    }

    /// Ensemble normalisé (minuscules) des bundle IDs refusés (liste intégrée + ajouts utilisateur).
    public var effectiveBlockedBundles: Set<String> {
        var set = Set(Self.builtInBlockedBundles.map { $0.lowercased() })
        for raw in blockedBundles {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !trimmed.isEmpty { set.insert(trimmed) }
        }
        return set
    }

    /// Retourne `true` si l'application visée est protégée par la liste noire intégrée ou utilisateur.
    public func isBlocked(bundleID: String?, appName: String?) -> Bool {
        if let bundle = bundleID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !bundle.isEmpty,
           effectiveBlockedBundles.contains(bundle) {
            return true
        }
        if let name = appName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !name.isEmpty,
           Self.builtInBlockedAppNames.contains(name) {
            return true
        }
        return false
    }

    enum CodingKeys: String, CodingKey {
        case enabled
        case blockedBundles = "blocked_bundles"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            enabled: try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true,
            blockedBundles: try c.decodeIfPresent([String].self, forKey: .blockedBundles) ?? []
        )
    }
}
