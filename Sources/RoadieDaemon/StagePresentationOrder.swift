import Foundation
import RoadieCore

/// Projection commune du rail et des destinations (SPEC-029). L'ordre persistant et les IDs restent
/// intacts ; seuls les membres réellement représentés et les stages nommées composent l'ordre visible.
struct StagePresentationOrder {
    let visibleStages: [PersistentStage]
    let emptyStageIDs: [StageID]

    init(scope: PersistentStageScope, liveWindowIDs: Set<WindowID>, now: Date = Date()) {
        visibleStages = scope.stages.compactMap { stage -> PersistentStage? in
            let represented = RailController.railDisplayStage(stage, liveWindowIDs: liveWindowIDs, now: now)
            let named = Self.isNamed(stage) && (stage.parkingState != .parked || !stage.members.isEmpty)
            guard !represented.members.isEmpty || named else { return nil }
            return represented
        }
        // Un membre absent du relevé n'est pas une place libre : ne jamais y mélanger une nouvelle
        // fenêtre. Les stages nommées ont déjà leur carte et ne sont pas le dépôt « prochaine vide ».
        emptyStageIDs = scope.stages.filter {
            $0.parkingState != .parked && $0.members.isEmpty && !Self.isNamed($0)
        }.map(\.id)
    }

    var visibleStageIDs: [StageID] { visibleStages.map(\.id) }

    var availableSlotCount: Int { visibleStageIDs.count + emptyStageIDs.count }

    func visiblePosition(of stageID: StageID) -> Int? {
        visibleStageIDs.firstIndex(of: stageID).map { $0 + 1 }
    }

    func stageID(at position: Int, allowingEmptySlots: Bool = false) -> StageID? {
        guard position > 0 else { return nil }
        let ordered = visibleStageIDs + (allowingEmptySlots ? emptyStageIDs : [])
        guard ordered.indices.contains(position - 1) else { return nil }
        return ordered[position - 1]
    }

    /// Choisit l'identifiant d'une nouvelle stage lorsqu'une position `N` dépasse les créneaux
    /// visibles/vides actuels : préfère `StageID(String(N))` s'il n'existe pas déjà dans
    /// `scope.stages` (pour ne jamais mélanger dans une stage contenant des membres persistés
    /// fermés), sinon le prochain identifiant numérique libre. Source unique partagée par
    /// `rules add-once --stage-position` et `stage assign-position --create`.
    static func stageIDForMissingPosition(_ position: Int, in scope: PersistentStageScope) -> StageID {
        let preferred = StageID(rawValue: String(position))
        if !scope.stages.contains(where: { $0.id == preferred }) {
            return preferred
        }
        let numericIDs = scope.stages.compactMap { Int($0.id.rawValue) }
        let (next, overflow) = (numericIDs.max() ?? scope.stages.count).addingReportingOverflow(1)
        guard !overflow else { return StageID(rawValue: "stage-\(UUID().uuidString.prefix(8).lowercased())") }
        return StageID(rawValue: String(next))
    }

    static func isNamed(_ stage: PersistentStage) -> Bool {
        let name = stage.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let generatedNames = [stage.id.rawValue, stage.origin?.stageID.rawValue].compactMap { $0 }.map { "Stage \($0)" }
        return !name.isEmpty && !generatedNames.contains(name)
    }

    static func name(_ stage: PersistentStage, position: Int) -> String {
        isNamed(stage) ? stage.name.trimmingCharacters(in: .whitespacesAndNewlines) : "Stage \(position)"
    }

    static func menuLabel(_ stage: PersistentStage, position: Int) -> String {
        isNamed(stage) ? "\(position) · \(name(stage, position: position))" : name(stage, position: position)
    }
}
