import AppKit
import CoreGraphics
import RoadieAX
import RoadieCore

@MainActor
public final class FocusFollowsMouseController {
    /// Mouvement minimal du curseur entre deux ticks pour agir (FR-011).
    private static let minimumMovement: CGFloat = 2

    private let snapshotService: SnapshotService
    private let configLoader: () -> RoadieConfig
    private var timer: Timer?
    private var mouseMonitors: [Any] = []
    private var configObservers: [NSObjectProtocol] = []
    private var configWatcher: RailFileWatcher?
    private var started = false
    private var lifecycleGeneration: UInt64 = 0
    private var lastFocusedWindowID: WindowID?
    private var lastMousePoint: CGPoint?
    private var isReading = false

    public init(
        snapshotService: SnapshotService = SnapshotService(),
        configLoader: @escaping () -> RoadieConfig = { ConfigReloadService.shared.currentConfig() }
    ) {
        self.snapshotService = snapshotService
        self.configLoader = configLoader
    }

    public func start() {
        UserInputActivity.shared.startMonitoring()
        if !started {
            started = true
            lifecycleGeneration &+= 1
            let onConfigChange: @MainActor () -> Void = { [weak self] in
                self?.syncActivation()
            }
            for name: Notification.Name in [.roadieConfigDidReload, .roadieSettingsDidChange] {
                configObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                    Task { @MainActor in onConfigChange() }
                })
            }
            configWatcher = RailFileWatcher(
                path: {
                    let active = ConfigReloadService.shared.state.activePath ?? RoadieConfigLoader.defaultConfigPath()
                    let expanded = NSString(string: active).expandingTildeInPath
                    return URL(fileURLWithPath: expanded).deletingLastPathComponent().path
                },
                observedFile: {
                    let active = ConfigReloadService.shared.state.activePath ?? RoadieConfigLoader.defaultConfigPath()
                    return NSString(string: active).expandingTildeInPath
                },
                onChange: onConfigChange
            )
            configWatcher?.start()
        }
        syncActivation()
    }

    public func stop() {
        started = false
        lifecycleGeneration &+= 1
        deactivateTracking()
        configWatcher?.stop()
        configWatcher = nil
        configObservers.forEach { NotificationCenter.default.removeObserver($0) }
        configObservers.removeAll()
    }

    /// Option désactivée : un réveil par seconde suffit pour voir un rechargement à chaud (SPEC-051 A-05).
    /// Conservé pour la compatibilité des tests ; le mode actif s'appuie désormais sur les événements souris et config.
    nonisolated static func timerInterval(enabled: Bool) -> TimeInterval {
        enabled ? 0.1 : 1
    }

    private func syncActivation() {
        guard started else { return }
        let enabled = configLoader().focus.focusFollowsMouse
        if enabled {
            activateTrackingIfNeeded()
        } else {
            deactivateTracking()
        }
    }

    private func activateTrackingIfNeeded() {
        guard started, mouseMonitors.isEmpty else { return }
        lastMousePoint = CGEvent(source: nil)?.location
        let interval = Self.timerInterval(enabled: true)
        let onMove: @MainActor () -> Void = { [weak self] in
            self?.scheduleOneShotTick(after: interval)
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { _ in
            MainActor.assumeIsolated { onMove() }
        }) { mouseMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { event in
            MainActor.assumeIsolated { onMove() }
            return event
        }) { mouseMonitors.append(local) }
    }

    private func deactivateTracking() {
        timer?.invalidate()
        timer = nil
        mouseMonitors.forEach { NSEvent.removeMonitor($0) }
        mouseMonitors.removeAll()
        lastMousePoint = nil
    }

    private func scheduleOneShotTick(after interval: TimeInterval) {
        guard started, timer == nil else { return }
        let generation = lifecycleGeneration
        let newTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.timer = nil
                guard self.started, self.lifecycleGeneration == generation else { return }
                await self.tick()
            }
        }
        newTimer.tolerance = interval * 0.2
        timer = newTimer
        RunLoop.main.add(newTimer, forMode: .common)
    }

    private func tick() async {
        guard started, !isReading else { return }
        let generation = lifecycleGeneration
        let enabled = configLoader().focus.focusFollowsMouse
        guard enabled else {
            deactivateTracking()
            return
        }
        guard let mousePoint = CGEvent(source: nil)?.location else { return }

        // FR-011 : agir seulement après un mouvement réel, jamais pendant un clic ou un drag.
        let previousPoint = lastMousePoint
        lastMousePoint = mousePoint
        guard let previousPoint,
              hypot(mousePoint.x - previousPoint.x, mousePoint.y - previousPoint.y) > Self.minimumMovement,
              !UserInputActivity.shared.isCapturedPointerHeld, NSEvent.pressedMouseButtons == 0,
              !WindowDragActivity.shared.isActive(includingReleaseGrace: false)
        else { return }

        isReading = true
        defer { isReading = false }
        guard let snapshot = await snapshotService.readerSnapshot(),
              started, lifecycleGeneration == generation,
              configLoader().focus.focusFollowsMouse, !UserInputActivity.shared.isCapturedPointerHeld,
              NSEvent.pressedMouseButtons == 0,
              !WindowDragActivity.shared.isActive(includingReleaseGrace: false),
              let currentPoint = CGEvent(source: nil)?.location,
              hypot(currentPoint.x - mousePoint.x, currentPoint.y - mousePoint.y) <= Self.minimumMovement
        else { return }
        guard let target = FocusFollowsMousePicker.targetWindow(at: mousePoint, in: snapshot),
              target.window.id != (snapshot.focusedWindowID ?? lastFocusedWindowID)
        else { return }

        if snapshotService.focus(target.window) {
            lastFocusedWindowID = target.window.id
        }
    }
}

/// Session de geste souris (A4, A17) : ouverte au clic, fermée au relâchement.
/// `windowID == nil` : clic hors de toute fenêtre gérée, aucun geste.
public struct GestureSession: Equatable, Sendable {
    public var windowID: UInt32?
    public var startFrame: CGRect?
    public var startLocation: CGPoint?
    public var startedAt: Date
    public var endedAt: Date?
    /// Preuve de mouvement avec le bouton gauche enfoncé ; un clic seul ne demande aucune attente AX.
    public var didDrag: Bool
    /// Vrai si macOS a émis un `AXWindowMoved` / `AXWindowResized` pendant cet appui (couvre tout
    /// déplacement personnalisé hors barre de titre/bordure).
    public var didObserveFrameChange: Bool

    public init(windowID: UInt32?, startFrame: CGRect?, startedAt: Date, endedAt: Date? = nil,
                didDrag: Bool = false, startLocation: CGPoint? = nil, didObserveFrameChange: Bool = false) {
        self.windowID = windowID
        self.startFrame = startFrame
        self.startLocation = startLocation
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.didDrag = didDrag
        self.didObserveFrameChange = didObserveFrameChange
    }

    /// Vrai si le geste peut déplacer ou redimensionner la fenêtre (barre de titre 64 pt, bande
    /// de bordure 12 pt, géométrie inconnue, ou événement AX de cadre déjà observé pendant le clic).
    /// Permet d'ignorer les simples sélections de texte dans le contenu sans jamais manquer un geste. O(1).
    public var couldAffectWindowGeometry: Bool {
        if didObserveFrameChange { return true }
        guard let startFrame, let startLocation else { return true }
        if !startFrame.insetBy(dx: 12, dy: 12).contains(startLocation) { return true }
        return startLocation.y - startFrame.minY <= 64
    }
}

/// Dernière saisie utilisateur (clic, touche, modificateur) vue par le processus (SPEC-016 FR-009).
/// La stage ne suit un changement de focus que si une saisie a eu lieu dans la seconde qui précède,
/// après la dernière disparition de fenêtre. Sans moniteur actif (CLI, processus qui ne l'a pas
/// démarré), aucune saisie n'est prouvée : le suivi est refusé (comportement conservateur, T211).
/// Le tiler, le rail, la bordure et le focus-souris démarrent le moniteur.
/// Tient aussi la session de geste souris (SPEC-017 A4, A17).
public final class UserInputActivity: @unchecked Sendable {
    public static let shared = UserInputActivity()

    static let inputWindow: TimeInterval = 1
    static let disappearanceExclusion: TimeInterval = 0.5

    /// Fenêtre gérée sous le curseur (coordonnées CoreGraphics) et sa frame, d'après le dernier snapshot.
    public typealias GestureTarget = @MainActor (CGPoint) -> (windowID: UInt32, frame: CGRect)?
    /// Tous les boutons relâchés ; `gestureEnded` : une session sur une fenêtre gérée vient de se fermer.
    public typealias ReleaseHandler = @MainActor (_ gestureEnded: Bool) -> Void

    private let lock = NSLock()
    private var monitoring: Bool
    private var lastInputAt: Date?
    private var monitors: [Any] = []
    private var gesture: GestureSession?
    private var finishedGesture: GestureSession?
    private var physicalReleaseObservedAt: Date?
    private var capturedPointerHeld = false
    private var gestureTarget: GestureTarget?
    private var releaseHandler: ReleaseHandler?
    private var dragStartHandler: (@MainActor (GestureSession) -> Void)?
    private var pressHandler: (@MainActor () -> Void)?

    /// `monitoring: true` simule un moniteur actif (tests).
    public init(monitoring: Bool = false) {
        self.monitoring = monitoring
    }

    /// Installe les moniteurs, une fois par processus, dans chaque processus qui fait suivre le
    /// focus ou qui range. `.flagsChanged` capte Cmd-Tab, dont le keyDown n'est pas livré.
    /// Le moniteur global ne voit pas les événements destinés à Roadie (navrail) : un moniteur
    /// local alimente la même session de geste (A17). La saisie qui autorise le suivi du focus
    /// (FR-009) reste celle du moniteur global, comme avant.
    @MainActor
    public func startMonitoring() {
        guard lock.withLock({ monitors.isEmpty }) else { return }
        let mask: NSEvent.EventTypeMask = [
            .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp, .keyDown, .flagsChanged,
        ]
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event, recordsInput: true) }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event, recordsInput: false) }
            return event
        }
        lock.withLock {
            monitors = [global, local].compactMap { $0 }
            monitoring = global != nil
        }
    }

    /// Branche la session de geste sur le tiler : `target` trouve la fenêtre sous le curseur au
    /// clic, `onRelease` reçoit chaque relâchement. Sans branchement, les sessions n'ont pas de cible.
    public func observeGestures(target: @escaping GestureTarget,
                                onPress: (@MainActor () -> Void)? = nil,
                                onDragStart: (@MainActor (GestureSession) -> Void)? = nil,
                                onRelease: @escaping ReleaseHandler) {
        lock.withLock {
            gestureTarget = target
            pressHandler = onPress
            dragStartHandler = onDragStart
            releaseHandler = onRelease
        }
    }

    @MainActor
    func handle(_ event: NSEvent, recordsInput: Bool) {
        guard !WindowDragNativeRelease.matches(event.cgEvent) else { return }
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == ModifierWindowGestureController.replayMarker {
            if recordsInput { recordInput() }
            return
        }
        switch event.type {
        case .leftMouseDown:
            if let point = event.cgEvent?.location ?? CGEvent(source: nil)?.location {
                mouseDown(at: point)
            }
        case .leftMouseUp:
            mouseUp(leftButton: true)
            return
        case .leftMouseDragged:
            mouseDragged()
            return
        case .rightMouseUp, .otherMouseUp:
            mouseUp(leftButton: false)
            return
        default:
            break
        }
        if recordsInput { recordInput() }
    }

    /// Ouvre la session de geste (A4) : fenêtre gérée sous le curseur et sa frame, ou aucune
    /// cible (bureau, navrail, fenêtre exclue). La cible est cherchée hors verrou, car le
    /// snapshot consulte aussi cet objet.
    @MainActor
    func mouseDown(at point: CGPoint, now: Date = Date()) {
        lock.withLock { pressHandler }?()
        let target = lock.withLock { gestureTarget }?(point)
        lock.withLock {
            physicalReleaseObservedAt = nil
            gesture = GestureSession(windowID: target?.windowID, startFrame: target?.frame, startedAt: now, startLocation: point)
        }
    }

    @MainActor
    func mouseDragged() {
        let first = lock.withLock { () -> GestureSession? in
            guard var current = gesture, !current.didDrag else { return nil }
            current.didDrag = true
            gesture = current
            return current
        }
        if let first, first.windowID != nil { lock.withLock { dragStartHandler }?(first) }
    }

    /// Relâchement d'un bouton. Celui du bouton gauche ferme la session ; une session sans cible
    /// ne produit aucun geste (A17). Un geste encore non consommé sur la même fenêtre garde sa
    /// frame de départ, pour qu'un double geste rapide ne perde pas le premier. Les boutons encore
    /// enfoncés retiennent les passes : l'ordonnanceur relit leur état avant d'agir.
    @MainActor
    func mouseUp(leftButton: Bool, now: Date = Date()) {
        let (ended, handler) = lock.withLock { () -> (Bool, ReleaseHandler?) in
            physicalReleaseObservedAt = nil
            return (leftButton ? finishGestureLocked(at: now) : false, releaseHandler)
        }
        handler?(ended)
    }

    /// Session en cours (bouton gauche enfoncé). nil hors geste.
    public var currentGesture: GestureSession? { lock.withLock { gesture } }

    /// Le glisser Roadie continue après la fin interne du glisser natif macOS.
    public var isCapturedPointerHeld: Bool { lock.withLock { capturedPointerHeld } }
    public func setCapturedPointerHeld(_ held: Bool) { lock.withLock { capturedPointerHeld = held } }

    /// Une poignée a réellement accepté le clic : elle remplace les interprétations natives
    /// courante et antérieure en attente. Le blocage physique des boutons reste indépendant. O(1).
    @MainActor
    public func claimExplicitResize() {
        lock.withLock {
            gesture = nil
            finishedGesture = nil
            physicalReleaseObservedAt = nil
        }
    }

    /// Un resize natif confirmé remplace seulement l'ancien geste de cette fenêtre.
    /// La session courante reste disponible aux observateurs ; aucun takeGesture concurrent.
    public func confirmNativeResize(_ session: GestureSession) {
        lock.withLock {
            guard gesture?.windowID == session.windowID, gesture?.startedAt == session.startedAt else { return }
            if finishedGesture?.windowID == session.windowID { finishedGesture = nil }
        }
    }

    /// Rattrapage générique d'un resize natif : quand macOS émet `AXWindowResized` sur une fenêtre
    /// tuilée pendant que le bouton gauche est physiquement enfoncé, rattache la session courante
    /// (ou en ouvre une) à cette fenêtre avec sa frame pré-resize. O(1).
    @discardableResult
    public func adoptPointerResize(
        windowID: UInt32,
        startFrame: CGRect,
        startLocation: CGPoint? = nil,
        now: Date = Date()
    ) -> GestureSession {
        lock.withLock {
            let startedAt = gesture?.startedAt ?? now
            let location = gesture?.startLocation ?? startLocation
            let adopted = GestureSession(
                windowID: windowID,
                startFrame: startFrame,
                startedAt: startedAt,
                didDrag: true,
                startLocation: location,
                didObserveFrameChange: true
            )
            gesture = adopted
            return adopted
        }
    }

    /// Signale qu'une fenêtre a réellement bougé ou changé de taille pendant l'appui en cours :
    /// même si le clic a démarré au centre du contenu (drag personnalisé), le geste sera réconcilié. O(1).
    public func noteWindowFrameEvent() {
        lock.withLock {
            if gesture != nil {
                gesture?.didObserveFrameChange = true
            }
        }
    }

    /// Le writer a enregistré les proportions du geste exact : la passe normale ne le rejoue pas.
    public func completeNativeResize(_ session: GestureSession) {
        lock.withLock {
            guard finishedGesture?.windowID == session.windowID,
                  finishedGesture?.startedAt == session.startedAt else { return }
            finishedGesture = nil
        }
    }

    /// Fin d'un geste explicite dans un mode qui conserve le traitement historique du maintainer.
    public func recordCompletedGesture(_ session: GestureSession) {
        lock.withLock { finishedGesture = session }
    }

    /// L'état physique peut précéder mouseUp : attendre son callback 300 ms au plus après
    /// relâchement observé, puis conserver le geste récupéré pour la passe qui consulte la garde.
    /// Un bouton encore appuyé reste bloquant, sans durée maximale de glissement. O(1).
    public func blocksLayout(mouseButtonsPressed: Bool, now: Date = Date()) -> Bool {
        lock.withLock {
            if capturedPointerHeld || mouseButtonsPressed {
                physicalReleaseObservedAt = nil
                return true
            }
            guard gesture != nil else { physicalReleaseObservedAt = nil; return false }
            guard let releasedAt = physicalReleaseObservedAt else {
                physicalReleaseObservedAt = now
                return true
            }
            guard releasedAt.addingTimeInterval(0.3) <= now else { return true }
            // Callback perdu : la passe qui consulte la garde peut consommer la session terminée.
            // Aucun handler n'est rappelé ici ; mouseUp tardif ne trouve plus de session à rejouer.
            _ = finishGestureLocked(at: releasedAt)
            return false
        }
    }

    /// Uniquement sous lock : fermeture/coalescence partagée par mouseUp et sa récupération.
    /// Ne déclenche aucun callback. La date reste celle du premier relâchement physique observé.
    private func finishGestureLocked(at endedAt: Date) -> Bool {
        guard var session = gesture else { return false }
        gesture = nil
        physicalReleaseObservedAt = nil
        guard session.windowID != nil else { return false }
        if let previous = finishedGesture, previous.windowID == session.windowID {
            session.startFrame = previous.startFrame
            session.startLocation = previous.startLocation
            session.startedAt = previous.startedAt
            session.didDrag = previous.didDrag || session.didDrag
            session.didObserveFrameChange = previous.didObserveFrameChange || session.didObserveFrameChange
        }
        session.endedAt = endedAt
        finishedGesture = session
        return true
    }

    /// Dernière session terminée sur une fenêtre gérée, consommée une seule fois (A17).
    public func takeGesture() -> GestureSession? {
        lock.withLock {
            defer { finishedGesture = nil }
            return finishedGesture
        }
    }

    /// Vrai si la session terminée en attente comporte un mouvement effectif (`didDrag`). O(1).
    public var hasPendingDraggedGesture: Bool {
        lock.withLock { finishedGesture?.didDrag == true }
    }

    /// Vrai si la session terminée en attente a bougé dans une zone pouvant affecter la géométrie
    /// d'une fenêtre (exclut les simples sélections de texte sans mouvement AX). O(1).
    public var hasPendingGeometryGesture: Bool {
        lock.withLock {
            guard let session = finishedGesture, session.didDrag else { return false }
            return session.couldAffectWindowGeometry
        }
    }

    public func recordInput(at date: Date = Date()) {
        lock.withLock { lastInputAt = date }
    }

    func allowsFocusChange(now: Date, lastDisappearanceAt: Date?) -> Bool {
        lock.withLock {
            if let lastDisappearanceAt,
               now.timeIntervalSince(lastDisappearanceAt) < Self.disappearanceExclusion {
                return false
            }
            guard monitoring else { return false }
            guard let lastInputAt,
                  now.timeIntervalSince(lastInputAt) <= Self.inputWindow
            else { return false }
            return lastDisappearanceAt.map { lastInputAt > $0 } ?? true
        }
    }
}

public enum FocusFollowsMousePicker {
    /// Au clic, inclut une bande de 8 points autour du cadre pour les poignées de resize.
    /// Le contenu d'une fenêtre reste prioritaire ; dans un interstice, prend le bord le plus proche.
    /// Une fenêtre visible sous le point qui n'est pas éligible (non gérée, panneau, stage
    /// inactive) masque celles de derrière : aucune cible.
    /// O(n × d), n = fenêtres, d = écrans : le focus garde son test strict.
    public static func gestureTargetWindow(at point: CGPoint, in snapshot: DaemonSnapshot) -> ScopedWindowSnapshot? {
        let windows = snapshot.windows.filter { !$0.window.isPointerPassthrough(in: snapshot.displays) }
        let frontIndex = windows.firstIndex {
            $0.window.isOnScreen && $0.window.frame.cgRect.contains(point)
        }
        if let frontIndex, isEligible(windows[frontIndex], in: snapshot) {
            return windows[frontIndex]
        }
        func distance(_ entry: ScopedWindowSnapshot) -> CGFloat {
            let frame = entry.window.frame.cgRect
            let dx = max(frame.minX - point.x, point.x - frame.maxX, 0)
            let dy = max(frame.minY - point.y, point.y - frame.maxY, 0)
            return dx * dx + dy * dy
        }
        // Un intérieur inéligible bloque seulement les poignées situées derrière lui en Z.
        // Le cadre décoratif d'une fenêtre située devant ne masque pas sa propre poignée.
        return windows.prefix(frontIndex ?? windows.count).filter { entry in
            isEligible(entry, in: snapshot)
                && entry.window.frame.cgRect.insetBy(dx: -8, dy: -8).contains(point)
        }.min { lhs, rhs in
            let left = distance(lhs), right = distance(rhs)
            if left != right { return left < right }
            let leftFocused = lhs.window.id == snapshot.focusedWindowID
            let rightFocused = rhs.window.id == snapshot.focusedWindowID
            if leftFocused != rightFocused { return leftFocused }
            return lhs.window.id.rawValue < rhs.window.id.rawValue
        }
    }

    /// Fenêtre que l'utilisateur voit sous le point, si elle est gérée dans la stage active.
    /// Une fenêtre plus petite cachée derrière n'est jamais choisie.
    // O(n) - n = fenêtres du snapshot.
    public static func targetWindow(at point: CGPoint, in snapshot: DaemonSnapshot) -> ScopedWindowSnapshot? {
        guard let front = frontWindow(at: point, in: snapshot), isEligible(front, in: snapshot) else { return nil }
        return front
    }

    /// Première fenêtre visible qui reçoit le pointeur, hors décorations identifiées.
    /// `snapshot.windows` suit l'ordre CoreGraphics (devant vers derrière).
    // O(n × d), n = fenêtres du snapshot, d = écrans.
    public static func frontWindow(at point: CGPoint, in snapshot: DaemonSnapshot) -> ScopedWindowSnapshot? {
        snapshot.windows.first { $0.window.isOnScreen && !$0.window.isPointerPassthrough(in: snapshot.displays)
            && $0.window.frame.cgRect.contains(point) }
    }

    private static func isEligible(_ entry: ScopedWindowSnapshot, in snapshot: DaemonSnapshot) -> Bool {
        guard let scope = entry.scope else { return false }
        return entry.window.isTileCandidate && snapshot.state.activeScope(on: scope.displayID) == scope
    }
}
