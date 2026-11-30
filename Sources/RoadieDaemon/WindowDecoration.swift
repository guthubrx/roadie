import Foundation
import RoadieAX
import RoadieCore

extension WindowSnapshot {
    /// Même critère pour l'occupation des poignées et la capture des bords natifs.
    /// O(t), t = longueur du titre, seulement pour le processus de décoration identifié.
    var isKnownBorderDecoration: Bool {
        appName == "borders" && bundleID.isEmpty
            && role == nil && subrole == nil && furniture == nil
            && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Le fond sans sous-rôle de Notification Center et les calques plein écran non interactifs
    /// (ex. bordure de partage d'écran Microsoft Teams « Sharing Indicator » : hors couche 0,
    /// sans élément AX ni mobilier, couvrant exactement un écran) laissent passer les clics macOS.
    /// Un vrai panneau (cadre partiel, rôle/sous-rôle AX ou mobilier connu) reste un obstacle. O(d), d = écrans.
    func isPointerPassthrough(in displays: [DisplaySnapshot]) -> Bool {
        if isKnownBorderDecoration { return true }
        guard !isTileCandidate, subrole == nil, displays.contains(where: { $0.frame == frame }) else {
            return false
        }
        if bundleID == "com.apple.notificationcenterui" { return true }
        return role == nil && furniture == nil
    }
}
