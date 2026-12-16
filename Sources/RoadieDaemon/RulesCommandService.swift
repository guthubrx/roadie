import Foundation
import RoadieAX
import RoadieCore

public struct RuleExplanation: Equatable, Codable, Sendable {
    public var matchedRuleID: String?
    public var evaluations: [RuleEvaluation]
    public var notEvaluated: [String]?

    public init(matchedRuleID: String?, evaluations: [RuleEvaluation]) {
        self.matchedRuleID = matchedRuleID
        self.evaluations = evaluations
    }
}

public struct RulesCommandService: Sendable {
    public var configPath: String?

    public init(configPath: String? = nil) {
        self.configPath = configPath
    }

    public func validate() -> ConfigValidationReport {
        do {
            let config = try RoadieConfigLoader.load(from: configPath)
            let items = WindowRuleValidator.validate(config.rules)
            if items.isEmpty {
                return ConfigValidationReport(items: [
                    ConfigValidationItem(level: .ok, path: "rules", message: "rules are valid")
                ])
            }
            return ConfigValidationReport(items: items)
        } catch {
            return ConfigValidationReport(items: [
                ConfigValidationItem(level: .error, path: configPath ?? RoadieConfigLoader.defaultConfigPath(), message: "rules decode failed: \(error)")
            ])
        }
    }

    public func list() throws -> [WindowRule] {
        try RoadieConfigLoader.load(from: configPath).rules
            .sorted(by: WindowRuleMatcher.precedes)
    }

    public func explain(window: WindowSnapshot, context: WindowRuleMatchContext = WindowRuleMatchContext()) throws -> RuleExplanation {
        let rules = try list().filter(\.enabled)
        let decision = WindowRuleEngine.decision(sortedRules: rules, window: window, context: context)
        var explanation = RuleExplanation(matchedRuleID: decision.matchedRuleID, evaluations: decision.evaluations)
        let remaining = rules.dropFirst(decision.evaluations.count)
        if !remaining.isEmpty { explanation.notEvaluated = remaining.map(\.id) }
        return explanation
    }
}
