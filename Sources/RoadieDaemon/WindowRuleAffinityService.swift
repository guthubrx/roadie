import Foundation
import RoadieAX
import RoadieCore

public enum WindowRuleAffinityKind: String, Equatable, Codable, Sendable {
    case app
    case appTitle = "app_title"
    case appRole = "app_role"
}

public struct WindowRuleAffinityResult: Equatable, Sendable {
    public var message: String
    public var changed: Bool
    public var path: String

    public init(message: String, changed: Bool, path: String) {
        self.message = message
        self.changed = changed
        self.path = path
    }
}

/// Choix de tuilage durable d'une application (SPEC-075) : toujours flotter ou toujours tuiler.
public enum WindowTilingChoice: String, Equatable, Sendable {
    case float
    case tile
}

public final class WindowRuleAffinityService: @unchecked Sendable {
    private let path: String
    private let eventLog: EventLog

    public init(
        path: String = RoadieConfigLoader.generatedRulesPath(),
        eventLog: EventLog = EventLog()
    ) {
        self.path = path
        self.eventLog = eventLog
    }

    public func saveAffinity(
        kind: WindowRuleAffinityKind,
        window: WindowSnapshot,
        scope: StageScope,
        display: DisplaySnapshot
    ) -> WindowRuleAffinityResult {
        do {
            var rules = try loadRules()
            var rule = affinityRule(kind: kind, window: window, scope: scope, display: display)
            if let index = rules.firstIndex(where: { $0.id == rule.id }) {
                // Le choix de tuilage de la même règle survit à la nouvelle affinité (SPEC-075 R4).
                rule.action.floating = rules[index].action.floating
                rule.action.manage = rules[index].action.manage
                rules[index] = rule
            } else {
                rules.append(rule)
            }
            try saveRules(rules)
            eventLog.append(RoadieEvent(
                type: "rule.affinity_saved",
                scope: scope,
                details: [
                    "ruleID": rule.id,
                    "kind": kind.rawValue,
                    "windowID": String(window.id.rawValue),
                    "app": window.appName,
                    "displayID": scope.displayID.rawValue,
                    "desktopID": String(scope.desktopID.rawValue),
                    "stageID": scope.stageID.rawValue,
                    "path": path
                ]
            ))
            return WindowRuleAffinityResult(message: tr("affinite creee: \(rule.id)", "affinity created: \(rule.id)"), changed: true, path: path)
        } catch {
            return WindowRuleAffinityResult(message: tr("affinite non creee: \(error)", "affinity not created: \(error)"), changed: false, path: path)
        }
    }

    public func removeAppAffinity(window: WindowSnapshot, scope: StageScope?) -> WindowRuleAffinityResult {
        do {
            let rules = try loadRules()
            let appRuleID = ruleID(kind: .app, window: window)
            // Le choix de tuilage reste : seule la destination de la règle de l'application est retirée.
            let filtered = rules.compactMap { rule -> WindowRule? in
                guard rule.id.hasPrefix("affinity-"), rule.match.app == window.appName else { return rule }
                guard rule.id == appRuleID, rule.action.floating != nil || rule.action.manage != nil else { return nil }
                var kept = rule
                kept.action.assignDesktop = nil
                kept.action.assignDisplay = nil
                kept.action.assignStage = nil
                kept.action.follow = nil
                return kept
            }
            guard filtered != rules else {
                return WindowRuleAffinityResult(message: tr("aucune affinite pour \(window.appName)", "no affinity for \(window.appName)"), changed: false, path: path)
            }
            try saveRules(filtered)
            eventLog.append(RoadieEvent(
                type: "rule.affinity_removed",
                scope: scope,
                details: [
                    "app": window.appName,
                    "removed": String(rules.count - filtered.count),
                    "path": path
                ]
            ))
            return WindowRuleAffinityResult(message: tr("affinite retiree: \(window.appName)", "affinity removed: \(window.appName)"), changed: true, path: path)
        } catch {
            return WindowRuleAffinityResult(message: tr("affinite non retiree: \(error)", "affinity not removed: \(error)"), changed: false, path: path)
        }
    }

    /// Choix de tuilage durable de l'application de cette fenêtre, lu dans sa règle. O(R).
    public func tilingChoice(for window: WindowSnapshot) -> WindowTilingChoice? {
        let id = ruleID(kind: .app, window: window)
        guard let rule = try? loadRules().first(where: { $0.id == id }) else { return nil }
        if rule.action.floating == true { return .float }
        if rule.action.manage == true { return .tile }
        return nil
    }

    /// Toutes les fenêtres de l'application, présentes et futures, flottent ou sont tuilées ; nil retire
    /// le choix. Porté par la règle `affinity-app-…` : une seule règle s'applique par fenêtre, l'affinité
    /// d'ouverture de la même règle est conservée (SPEC-075 R4). O(R).
    public func saveTiling(_ choice: WindowTilingChoice?, window: WindowSnapshot) -> WindowRuleAffinityResult {
        do {
            var rules = try loadRules()
            let id = ruleID(kind: .app, window: window)
            var rule = rules.first(where: { $0.id == id })
                ?? WindowRule(id: id, enabled: true, priority: 9_000, stopProcessing: true, match: RuleMatch(app: window.appName))
            rule.action.floating = choice == .float ? true : nil
            rule.action.manage = choice == .tile ? true : nil
            rules.removeAll { $0.id == id }
            let action = rule.action
            if action.floating != nil || action.manage != nil || action.assignStage != nil
                || action.assignDesktop != nil || action.assignDisplay != nil {
                rules.append(rule)
            }
            try saveRules(rules)
            eventLog.append(RoadieEvent(type: "rule.tiling_saved", details: [
                "ruleID": id, "app": window.appName, "choice": choice?.rawValue ?? "none", "path": path
            ]))
            return WindowRuleAffinityResult(message: "tuilage \(choice?.rawValue ?? "retire"): \(window.appName)", changed: true, path: path)
        } catch {
            return WindowRuleAffinityResult(message: tr("tuilage non enregistre: \(error)", "tiling not saved: \(error)"), changed: false, path: path)
        }
    }

    private func affinityRule(
        kind: WindowRuleAffinityKind,
        window: WindowSnapshot,
        scope: StageScope,
        display: DisplaySnapshot
    ) -> WindowRule {
        var match = RuleMatch(app: window.appName)
        switch kind {
        case .app:
            break
        case .appTitle:
            match.title = window.title
        case .appRole:
            match.role = window.role
            match.subrole = window.subrole
        }
        return WindowRule(
            id: ruleID(kind: kind, window: window),
            enabled: true,
            priority: 9_000,
            stopProcessing: true,
            match: match,
            action: RuleAction(
                assignDesktop: String(scope.desktopID.rawValue),
                assignDisplay: display.name.isEmpty ? display.id.rawValue : display.name,
                assignStage: scope.stageID.rawValue,
                follow: false
            )
        )
    }

    private func ruleID(kind: WindowRuleAffinityKind, window: WindowSnapshot) -> String {
        var parts = ["affinity", kind.rawValue, slug(window.bundleID.isEmpty ? window.appName : window.bundleID)]
        switch kind {
        case .app:
            break
        case .appTitle:
            parts.append(stableHash(window.title))
        case .appRole:
            parts.append(slug([window.role, window.subrole].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "-")))
        }
        return parts.joined(separator: "-")
    }

    private func loadRules() throws -> [WindowRule] {
        try RoadieConfigLoader.loadRulesFile(from: path)
    }

    private func saveRules(_ rules: [WindowRule]) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let text = render(rules)
        // Relire le texte produit avant de remplacer le fichier : une règle altérée ne doit jamais être écrite (REL-035).
        let check = FileManager.default.temporaryDirectory
            .appendingPathComponent("roadie-rules-check-\(UUID().uuidString).toml")
        defer { try? FileManager.default.removeItem(at: check) }
        try text.write(to: check, atomically: true, encoding: .utf8)
        let reloaded = try RoadieConfigLoader.loadRulesFile(from: check.path)
        guard reloaded == rules.sorted(by: { $0.id < $1.id }) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "les regles relues different des regles a ecrire"])
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func render(_ rules: [WindowRule]) -> String {
        var lines: [String] = [
            "# Roadie generated rules.",
            "# Edit by hand only if you accept that the titlebar menu may overwrite matching affinity-* rules.",
            ""
        ]
        for rule in rules.sorted(by: { $0.id < $1.id }) {
            lines.append("[[rules]]")
            lines.append("id = \"\(toml(rule.id))\"")
            lines.append("enabled = \(rule.enabled ? "true" : "false")")
            lines.append("priority = \(rule.priority)")
            lines.append("stop_processing = \(rule.stopProcessing ? "true" : "false")")
            lines.append("")
            lines.append("[rules.match]")
            append("app", rule.match.app, to: &lines)
            append("app_regex", rule.match.appRegex, to: &lines)
            append("title", rule.match.title, to: &lines)
            append("title_regex", rule.match.titleRegex, to: &lines)
            append("command_regex", rule.match.commandRegex, to: &lines)
            append("role", rule.match.role, to: &lines)
            append("subrole", rule.match.subrole, to: &lines)
            append("display", rule.match.display, to: &lines)
            append("desktop", rule.match.desktop, to: &lines)
            append("stage", rule.match.stage, to: &lines)
            appendBool("is_floating", rule.match.isFloating, to: &lines)
            lines.append("")
            lines.append("[rules.action]")
            append("assign_desktop", rule.action.assignDesktop, to: &lines)
            append("assign_display", rule.action.assignDisplay, to: &lines)
            append("assign_stage", rule.action.assignStage, to: &lines)
            appendBool("follow", rule.action.follow, to: &lines)
            // Les autres actions des règles du fichier doivent survivre à la réécriture (REL-029).
            appendBool("manage", rule.action.manage, to: &lines)
            appendBool("exclude", rule.action.exclude, to: &lines)
            appendBool("floating", rule.action.floating, to: &lines)
            append("layout", rule.action.layout, to: &lines)
            if let gapOverride = rule.action.gapOverride {
                lines.append("gap_override = \(gapOverride)")
            }
            append("scratchpad", rule.action.scratchpad, to: &lines)
            appendBool("emit_event", rule.action.emitEvent, to: &lines)
            appendBool("remember_frame", rule.action.rememberFrame, to: &lines)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private func append(_ key: String, _ value: String?, to lines: inout [String]) {
        // Une chaîne vide reste écrite : "title = \"\"" ne correspond qu'à un titre vide, l'absence du champ à tous (REL-035).
        guard let value else { return }
        lines.append("\(key) = \"\(toml(value))\"")
    }

    private func appendBool(_ key: String, _ value: Bool?, to lines: inout [String]) {
        guard let value else { return }
        lines.append("\(key) = \(value ? "true" : "false")")
    }

    /// Échappe une chaîne TOML entre guillemets : `"`, `\\` et tout caractère de contrôle (REL-035).
    private func toml(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x22: escaped += "\\\""
            case 0x5C: escaped += "\\\\"
            case 0x00...0x1F, 0x7F: escaped += String(format: "\\u%04X", scalar.value)
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }

    private func slug(_ value: String) -> String {
        let lower = value.lowercased()
        let joined = lower.unicodeScalars
            .map { scalar in CharacterSet.alphanumerics.contains(scalar) ? String(scalar) : "-" }
            .joined()
        let compact = joined
            .split(separator: "-")
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return compact.isEmpty ? "window" : compact
    }

    private func stableHash(_ value: String) -> String {
        let hash = value.utf8.reduce(UInt64(14_695_981_039_346_656_037)) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }
}
