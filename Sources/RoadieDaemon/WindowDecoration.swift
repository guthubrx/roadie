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

    /// Calques non interactifs de Window Server (curseur matériel `Cursor`, pastilles `StatusIndicator`) :
    /// ils apparaissent en couche système tout devant (`layer ≈ 2147483630`) et ne doivent jamais
    /// masquer la fenêtre sous le pointeur au clic ou au resize. `Menubar` reste exclu. O(1).
    var isWindowServerPointerOverlay: Bool {
        appName == "Window Server" && bundleID.isEmpty
            && !isTileCandidate && role == nil && subrole == nil && furniture == nil
            && title != "Menubar"
    }

    /// Le fond sans sous-rôle de Notification Center, les calques système de Window Server (`Cursor`,
    /// `StatusIndicator`) et les calques plein écran non interactifs (ex. bordure de partage d'écran
    /// Microsoft Teams « Sharing Indicator » : hors couche 0, sans élément AX ni mobilier, couvrant
    /// exactement un écran) laissent passer les clics macOS.
    /// Un vrai panneau (cadre partiel d'une application, rôle/sous-rôle AX ou mobilier connu) reste un obstacle. O(d), d = écrans.
    func isPointerPassthrough(in displays: [DisplaySnapshot]) -> Bool {
        if isKnownBorderDecoration || isWindowServerPointerOverlay { return true }
        guard !isTileCandidate, subrole == nil, displays.contains(where: { $0.frame == frame }) else {
            return false
        }
        if bundleID == "com.apple.notificationcenterui" { return true }
        return role == nil && furniture == nil
    }
}
