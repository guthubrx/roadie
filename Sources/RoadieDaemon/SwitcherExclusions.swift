import Foundation
import RoadieCore

/// Sens interdit des cartes du sélecteur (session 137) : l'application rejoint une liste des Paramètres, annulable.
enum SwitcherExclusions {
    static let windows = "switcher.excluded_bundles"
    static let clickZones = "switcher.zone_click_excluded_bundles"

    enum Result { case added, alreadyPresent, rejected }
    static func add(_ bundleID: String, to id: String, settings: SettingsService = SettingsService()) -> Result {
        guard !bundleID.isEmpty, let descriptor = SettingsCatalog.find(id: id),
              case .success(.list(let values)) = settings.collection(of: descriptor) else { return .rejected }
        guard !values.contains(.string(bundleID)) else { return .alreadyPresent }
        guard case .applied = settings.setCollection(id, .list(values + [.string(bundleID)]),
                                                      expected: .list(values)) else { return .rejected }
        return .added
    }
}
