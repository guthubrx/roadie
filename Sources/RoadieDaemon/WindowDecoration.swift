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
    /// filet de sécurité si `cgLayer` est absent d'une fixture ou d'un relevé partiel. `Menubar` reste exclu. O(1).
    var isWindowServerPointerOverlay: Bool {
        appName == "Window Server" && bundleID.isEmpty
            && !isTileCandidate && role == nil && subrole == nil && furniture == nil
            && title != "Menubar"
    }

    /// Critère générique CoreGraphics + Accessibilité des surfaces qui laissent passer les clics macOS :
    /// 1. Décorations connues (`borders`) ou fenêtres totalement transparentes (`cgAlpha <= 0.01`) ou sous le bureau (`cgLayer < 0`).
    /// 2. Tout calque système/overlay en couche extrême (`cgLayer >= 1000`, au-dessus des panneaux applicatifs
    ///    et barres flottantes qui vivent entre `0` et `~25`) sans élément AX (`role == nil && subrole == nil && furniture == nil`) :
    ///    couvre génériquement `Cursor`, `StatusIndicator`, bordures de partage d'écran (Teams, Zoom, Webex, OBS, Loom…), HUD.
    /// 3. Fonds plein écran non interactifs en couche basse (ex. fond de Notification Center).
    /// Les vrais panneaux flottants (cadre partiel en couche basse, ex. barre de contrôle Teams `layer = 19`, ou rôle/sous-rôle AX)
    /// restent bloquants. O(d), d = écrans.
    func isPointerPassthrough(in displays: [DisplaySnapshot]) -> Bool {
        if isKnownBorderDecoration || isWindowServerPointerOverlay { return true }
        if cgAlpha <= 0.01 || cgLayer < 0 { return true }
        guard !isTileCandidate, subrole == nil else { return false }
        if cgLayer >= 1000 && role == nil && furniture == nil { return true }
        guard displays.contains(where: { $0.frame == frame }) else { return false }
        if bundleID == "com.apple.notificationcenterui" { return true }
        return role == nil && furniture == nil
    }
}
