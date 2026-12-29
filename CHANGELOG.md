# Changelog

Changements livrés dans chaque version. Les notes de release précisent la mise à
jour et les limites connues ; les README décrivent la version courante.

## Non publié

- Correctif blocage du sélecteur `⌘Tab` après un échec d'activation asynchrone (`context changed`) : `WindowSwitcherController.handleAsyncActivationResult` ne ré-assigne plus jamais une session fermée (`panel == nil`, moniteurs retirés) dans `self.session` (ignore les dépassements de génération `context changed` / `superseded` et ouvre une session neuve sur vrai échec), garde d'invariant `session.panel != nil` sur `hotkeyPressed`/`cycle`/`recoverAfterFailure`, et annulation du fondu `EffectAnimator` dans `WindowSwitcherPanel.prepareForReuse`.
- Ultra-réactivité sur les quatre axes (Spec 178) :
  - **Bascules de stages et préréglages de vitesse (Axe A)** : nouveau profil d'animation `snappy` (`80 ms`, `ease_out`) dans `[fx.animations].profile` et nouveau réglage `[fx.animations].stage_scene` (`false` par défaut pour des bascules directes sans double capture ScreenCaptureKit de `90 à 220 ms`, réactivable dans Paramètres > Effets) ; suppression du second relevé Accessibilité redondant dans `StageCommands.switchDisplay` via `SnapshotService.reconciledSnapshot(reusing:)` ; déport du focus Accessibilité hors `@MainActor` (annulable par génération).
  - **Déplacements et commandes fenêtres sans gel `@MainActor` (Axe B)** : `SnapshotService.fastCommandSnapshot()` réutilise le relevé mémoire encore frais sans événement AX intermédiaire sur les commandes chaudes (`StageCommands`, `WindowCommands`, `LayoutCommandService`) ; `FrameTransitionRuntime.scheduleImmediateAsync` route même les placements hors animation sur `InteractiveFrameDispatcher` par PID (annulable par génération, zéro blocage `@MainActor`).
  - **NavRail instantané (Axe C)** : mise en cache mémoire de `RailVisualConfig` par `(chemin, mtime)` dans `RailController.renderPanels()`, retour visuel optimiste immédiat au clic sur une stage (`RailPanel.setActiveStageOptimistic` / `StageCardView.setActiveOptimistic`), et suivi de survol/auto-hide porté à `16 ms` (au lieu de `80 ms`, toujours zéro timer au repos).
  - **Sélecteur `⌘Tab` instantané à `t = 0 ms` (Axe D)** : affichage immédiat depuis le cache mémoire `provisionalLoad()` dès l'appui sur `⌘Tab` avec réconciliation asynchrone silencieuse, réutilisation du panneau `WindowSwitcherPanel` (`prepareForReuse`) et du cache d'icônes `SharedAppIconCache`, et déport hors `@MainActor` de `WindowSwitcherService.activate` pour toutes les fenêtres en libérant immédiatement la session UI au relâchement de `⌘`.
- Annulation du sélecteur de fenêtres par `⌘Échap` (ou `Échap` avec le modificateur de navigation maintenu pendant `⌘Tab` / `⌥Tab` / `⌃Tab`) : `WindowSwitcherHotkeyRegistry` intercepte désormais la touche `Échap` (`keyCode == 53`) directement sur le fil dédié `CGEventTap` et en variantes Carbon avec modificateurs maintenus ; `WindowSwitcherController.handleEscape()` ferme immédiatement le sélecteur et laisse la fenêtre courante active sans bascule au relâchement de `⌘`.
- Architecture haute charge en quatre paliers (Spec 177) :
  - **Palier 1 (priorité système, résilience AX et dégradation douce)** : `ProcessType = Interactive` et `Nice = -5` dans le LaunchAgent (`scripts/install`, `scripts/install-release.sh`) + activité `ProcessInfo.beginActivity([.userInitiatedAllowingIdleSystemSleep, .latencyCritical])` contre App Nap dans `roadied` ; fenêtre de reprise `@MainActor` portée à `2 s` (`producerObservationMaxAge`) et reprise anti-spirale (`allowConcurrentObservationChange`) dans `LayoutMaintainer.prepareTick()` / `SnapshotService.readerSnapshot` ; `AXMessaging.observationTimeout` (`0,25 s`) appliqué aux fenêtres enfants, boutons plein écran et `focusedWindowID` avec `AXUnresponsiveApps.slowCallThreshold = 0,18 s` (restauration `0,5 s` avant écriture) ; réutilisation du focus système brut relevé hors `@MainActor` pendant `prepareTick()` ; réduction des sondes `window_discovery` inutiles ; et détecteur automatique `SystemCongestionMonitor` (latence observation `>= 150 ms`, écriture AX `>= 80 ms` ou charge CPU `>= 1,5x` les cœurs).
  - **Palier 2 (fil dédié `CGEventTap`)** : création de `DedicatedEventTapThread` (fil `.userInteractive` muni de son propre `CFRunLoop`) hébergeant les trois `CGEventTap` permanents (`WindowSwitcherHotkeyRegistry`, `ModifierWindowGestureController`, `WindowDragReorderController`) avec pré-filtrage rapide sous verrou (`OSAllocatedUnfairLock`) afin que les frappes ordinaires et déplacements souris n'attendent jamais `@MainActor` et ne provoquent plus `tapDisabledByTimeout`.
  - **Palier 3 (`StageStore` en RAM, sélecteur et requêtes hors `@MainActor`)** : `StageStoreMemoryRuntime` (état canonique en mémoire + persistance disque coalescée asynchrone à `50 ms` sur file `.utility`, recharge automatique sur édition externe, flush synchrone garanti à l'arrêt via `ShutdownRegistry`) ; sortie de `Thread.sleep` hors `@MainActor` dans `WindowSwitcherController.validate` pour les fenêtres plein écran, masquées ou sur un autre bureau ; exécution des requêtes lecture seule `roadie query ...` sur `CommandSocketServer.agentQueue` depuis le relevé mémoire (`cachedGestureSnapshot()`) ; et bascule congestionnée de `FrameTransitionRuntime.schedule` vers un lot final unique asynchrone par PID (`InteractiveFrameDispatcher`, annulable par génération, zéro trame intermédiaire 120 Hz et zéro capture ScreenCaptureKit).
  - **Palier 4 (observation incrémentale dirty-PID et priorité entrantes)** : vérification de `AXAttributeCache.reusableAttributes` avant `AXApplicationWindows(pid:)` avec `volatileTTL = 60 s` tout en conservant le cache d'index AX des processus inchangés (zéro IPC AX pour les processus d'arrière-plan stables) ; et placement prioritaire des fenêtres entrantes visibles (`!preservesSize`) avant les masquages (`preservesSize`) dans `FrameTransitionRuntime` et `SnapshotService.apply`.
- Allègement, réactivité et résilience du daemon sous forte charge (Spec 174) :
  - Suppression du bruit AX sur sous-éléments d'interface (`AXWindowEventObserver.handleEvent`) : ignore les événements `AXUIElementDestroyed` sans `windowID` (environ 39 % des ticks inutiles observés en production) tout en conservant toutes les destructions de fenêtres suivies.
  - Filtrage des glisser-déposer de sélection de texte (`FocusFollowsMouseController` / `roadied/main.swift`) : les clics-glissers dans le contenu d'une fenêtre (hors barre de titre de 64 pt, hors bordure de 12 pt et sans événement `AXWindowMoved`/`AXWindowResized`) ne déclenchent plus de relevé AX complet ni de tick `drag` au relâchement (environ 22 % des ticks inutiles).
  - Écriture asynchrone regroupée pour `EventLog` (`EventLogBatchWriter`) : plus aucun `flock`/`open`/`write`/`close` synchrone sur `@MainActor` (lots jusqu'à 32 lignes ou 100 ms, flush synchrone garanti dans `tail(limit:)` et à l'arrêt via `ShutdownRegistry`).
  - Quarantaine AX progressive (`5 s -> 15 s -> 30 s` sur timeouts consécutifs, réinitialisée au premier succès) et timeout réduit à `0,25 s` pour les lectures passives d'observation (`AXMessaging.observationTimeout`), tout en gardant `0,5 s` pour les écritures de géométrie.
  - Redémarrage propre sans réaffichage massif des stages inactives (`RestoreSafetyService.startRun(skipManagedInactiveStages: true)`) : seul un orphelin masqué hors stage gérée est ramené au démarrage de `roadied`, tandis que `restore-watch` / `unhideAll` continue de tout restaurer en cas d'arrêt ou de crash durable.
  - Mémoire graphique allégée et captures ScreenCaptureKit bornées (`RailThumbnailStore`, `RailController`, `OverviewController`) : rafraîchissement ralenti à `60 s` pour les fenêtres parquées déjà en cache, libération immédiate du cache haute définition à la fermeture de la Vue d'ensemble (`purgeDetailedCache()`), déport de `looksBlank` et `detachedSRGBBitmapCopy()` hors `@MainActor` sur file utilitaire (sans alimenter `detailed` pour les petites vignettes du rail au repos), et garde-fou temporel de `4 s` à reprise unique autour de `SCShareableContent` et `SCScreenshotManager.captureImage` pour éliminer les fuites `SWIFT TASK CONTINUATION MISUSE` et les verrous de capture figés.
  - Passe 2 mesurée par profilage live (`sample`, `footprint`, `CGWindowList`) : cache `stat` mémoire sur `RailRuntimeStateStore.load()` et résolution unique par passe de `OuterGapsContext` dans `SnapshotService.reconcileTrees` ; réduction à `.zero` des panneaux temporaires à la fermeture (`DropPreviewOverlayWindow`, `OverviewPanel`, `ZoneThumbnails`) et refonte de la bordure active (`BorderPanel` / `BorderStripLayout`) en 4 bandes périmétriques non chevauchantes découpant le même tracé arrondi (tampon mémoire divisé de ~`45 Mo` à ~`1,2 Mo` sur grand écran Retina) ; `RestoreSafetyRuntimeController` rendu événementiel sur `roadieSnapshotDidPublish` avec battement `30 s` (au lieu d'une lecture disque `stages.json` toutes les `2 s`), écriture asynchrone hors `@MainActor` pour `DaemonStatusPublisher`, correction de `TickScheduler.buttonsReleased(gestureEnded: false)` qui injectait encore des ticks `drag` parasites, et ajout de `timer.tolerance` sur les minuteurs de fond.
  - Passe 3 guidée par `heap` et `sample` : plafonnement de `LauncherRecentFiles` aux `2 000` fichiers ouverts les plus récents (`maxCachedEntries = 2_000` au lieu de `nil` sur 10 ans, divisant la mémoire heap de ~`47,5 Mo` à ~`14 Mo` tout en gardant Spotlight complet intact) ; passage de `DividerResizeRuntime` en événementiel sur `roadieSnapshotDidPublish` / `roadieWindowFramesDidRepublish` en mode monolithique (supprimant le dernier polling permanent `0,15 s` = `400` réveils/min) ; filtrage de `BorderController.handlePointerEvent` pour ne plus lancer `dragTimer` (`0,12 s`) ni rafraîchir sur les sélections de texte et clics simples ; et lectures CoreFoundation directes (`CFArray`/`CFDictionary`) dans `LiveSystemSnapshotProvider` (`existingWindowPIDs`, `windows`, `lightweightWindows`) supprimant le pontage `as? [[String: Any]]` tout en préservant l'ordre Z compositeur.
- Fiabilisation complète du placement silencieux (`rules add-once`, `--stage-position`, `[[rules]]` avec `follow = false` et nouveau critère `command_regex`) :
  - Levée du blocage en tête de file FIFO dans `OneShotWindowRulesStore` / `LayoutMaintainer` : `matchingRules(for:now:)` permet d'évaluer toutes les règles ponctuelles correspondantes sans qu'une règle différée (`.deferred`) ne bloque les règles valides situées derrière elle.
  - Création automatique de créneau pour `--stage-position N` : lorsqu'une règle ponctuelle vise une position au-delà des stages visibles/vides actuelles, Roadie crée une stage dédiée (`Stage N` si l'identifiant est libre, sinon prochain ID numérique libre sans jamais mélanger avec une stage à membres persistés fermés) au lieu de différer indéfiniment.
  - Protection et restitution de focus unifiées (`preserveFocusForSilentPlacement`) : les règles persistantes `[[rules]]` avec `follow = false` protègent désormais la stage active (3 s) et restituent le focus précédent exactement comme `rules add-once --no-follow`.
  - Nouveau critère `command_regex` (`RuleMatch.commandRegex`, `--command-regex` sur `rules add-once`, `--command-line` sur `rules explain`, lecture macOS `KERN_PROCARGS2` bornée strictement à `argv[0..<argc]` sans jamais lire `envp`, cache par `(pid, startTime)`) permettant de cibler durablement les navigateurs lancés par Playwright/automatisation sans toucher le navigateur personnel.
  - Compléments `N+1` : factorisation de `StagePresentationOrder.stageIDForMissingPosition` avec support de `--create` sur `roadie stage assign-position N` (et message explicite indiquant le nombre de créneaux disponibles sans `--create`), ajout des colonnes `POS` (position réelle sur le rail) et `LIVE` (fenêtres actuellement ouvertes) dans `roadie stage list`, et masquage automatique des popups/bulles secondaires (ex. « Translate this page? ») appartenant à un PID dont 100 % des fenêtres gérées sont sur une stage inactive (en préservant toujours le focus actif, le PiP, les scratchpads, les fenêtres flottantes/exclues par règle et les processus système).
- Architecture générique de résistance du resize natif aux calques macOS et aux clics manqués : `WindowSnapshot` conserve désormais `cgLayer` (`kCGWindowLayer`) et `cgAlpha` (`kCGWindowAlpha`, rétrocompatible JSON) afin que `WindowDecoration.isPointerPassthrough` ignore génériquement les surfaces transparentes (`cgAlpha <= 0.01`), sous-bureau (`cgLayer < 0`) et overlays non-AX à couche extrême (`cgLayer >= 1000`, couvrant sans liste d'apps curseurs, pastilles, bordures de partage d'écran Teams/Zoom/Webex/OBS/Loom et HUDs) tout en gardant bloquants les vrais panneaux flottants à couche basse (ex. barre de contrôle à `layer = 19`) ; en filet de sécurité, `NativeResizeRuntime.recoverFromPointerResize` rattache automatiquement une session de resize natif lorsqu'un `AXWindowResized` arrive sur une fenêtre tuilée pendant un clic gauche physiquement tenu (`NSEvent.pressedMouseButtons & 1 != 0`, hors drag/divider/session confirmée), avec mise à jour temps réel des voisines et sauvegarde de l'arbre BSP au relâchement.
- Resize natif et glisser-déposer immunisés contre la fenêtre `Cursor` de `Window Server` : lorsque macOS compose le curseur comme fenêtre système (`Window Server` / `Cursor`, couche `2147483630`, `28×40`) en tête de `CGWindowList`, un clic dans cette zone juste après un relevé retournait `windowID: none` et ramenait la fenêtre redimensionnée à sa taille d'origine. `WindowSnapshot.isPointerPassthrough` ignore désormais les calques non interactifs de `Window Server` (`Cursor`, `StatusIndicator`, hors `Menubar`).
- Recherche à l'écran + OCR local Vision fiabilisée multi-fenêtres et multi-écrans : `LiveAppTargetProvider.visibleWindows()` exclut désormais les fenêtres parquées sur des stages inactives (`isParkedOffDisplays`), `TargetSearchModel.maxTargets` passe de `500` à `2500` pour ne plus tronquer les fenêtres visibles arrivant en 2ᵉ/3ᵉ position (ex. Thunderbird, Outlook, Teams, Firefox), le plafond OCR par fenêtre passe à `350–500` lignes pour les tableaux denses 4K, et `ScreenSearchOCRService.recognize` ne supprime une ligne OCR en recouvrement AX que si le contrôle AX expose déjà ce texte.
- Resize natif et glisser-déposer préservés pendant un partage d'écran (ex. bordure plein écran `Sharing Indicator` de Microsoft Teams) : `WindowSnapshot.isPointerPassthrough` laisse désormais passer les clics à travers les calques plein écran non interactifs (hors couche 0, sans rôle/sous-rôle/mobilier AX et couvrant exactement un écran), tout en conservant bloquants les vrais panneaux flottants (comme la barre de contrôle de partage).
- Vision, lecture, capture chirurgicale et attente réactive pour agents IA (`roadie agent`, `window resize`, Spec 173) :
  - `roadie agent find`, `roadie agent read`, `roadie agent capture` et `roadie agent wait` exécutés hors `@MainActor` sur une file concurrente dédiée du socket daemon (`CommandSocketServer.agentQueue`, zéro gel de la boucle WM 120 Hz, délai client dynamique jusqu'à `130 s` pour `wait`, résolution relative de `--out`), fonctionnant sur les fenêtres actives **et** sur celles parquées dans des stages inactives (`onScreenWindowsOnly: false`, scan AX monocible sans rejet `isCovered`, buffers `IOSurface` détachés via `detachedSRGBBitmapCopy()`, `visibility` + `freshnessWarning` sur Chromium/Electron inactif).
  - Gestion complète des occurrences multiples (`index: 0..N-1` triés haut→bas / gauche→droite, `--occurrence 0|N|union|all`, `matchCount` et `otherMatches` systématiques) et contrôle précis de la zone (`--pad`, `--pad-x`/`--pad-y`, `--box WxH`, `--rect X,Y,W,H`).
  - Sécurité par liste noire stricte non contournable (`[agent].enabled` dans `Paramètres > Général > Modules activables`, `AgentConfig.builtInBlockedBundles` pour `KeePassXC`, `1Password`, `Bitwarden`, `Keychain Access`, `LastPass`, `Dashlane`, `Enpass`, `NordPass`, `Secrets`, extensible via `[agent].blocked_bundles`, rejet absolu des `AXSecureTextField`, zéro texte capturé dans `events.jsonl`).
  - `roadie window resize [--window ID] --size WxH` : redimensionnement exact d'une fenêtre (active ou sur stage inactive) sans vol de focus.
- Resize manuel fiabilisé contre les faux minima d'animation : empêche `WrittenFrameRegistry` / `LayoutMaintainer` de confirmer une image intermédiaire d'animation (`outsideBudget`) relue en retard (ex. sortie de zoom Firefox) comme taille minimale permanente (`treeMinimums`), empêche `BSPNativeResize` de brider la fenêtre que l'utilisateur est lui-même en train de réduire sous un ancien minimum enregistré, et réfute automatiquement tout `treeMinimums` dès qu'un resize natif (`NativeResizeRuntime`) ou un relevé réel observe une taille plus petite.
- Placement silencieux ciblé, règles ponctuelles `rules add-once` et `query stages` enrichi (Spec 172) :
  - `roadie stage assign` et `roadie stage assign-position` acceptent désormais `--window <WINDOW_ID>`, `--display <INDEX|UUID|NOM>`, `--stage-position <1..N>` et `--follow|--no-follow` : déplacement silencieux vers une stage inactive d'un autre écran sans bascule de stage active, sans vol de focus et sans création de stage parasite sur l'écran courant.
  - `roadie window display <INDEX|UUID|NOM>` accepte `--window <WINDOW_ID>` et `--follow|--no-follow`, résout par indice/UUID/nom et corrige l'échec `attempted=0 applied=0` (code 1) sur une fenêtre fraîchement ouverte (ex. Chrome/Playwright).
  - Règles ponctuelles éphémères en mémoire (`OneShotWindowRulesStore`) : `roadie rules add-once --app|--bundle-id|--title-prefix|--pid ... --display|--desktop|--stage|--stage-position ... [--no-follow|--follow] [--ttl 30]`, `rules list-once` et `rules clear-once`, évaluées immédiatement par `LayoutMaintainer` dès la création de fenêtre avec consommation unique, expiration paresseuse (zéro timer, zéro écriture `roadies.toml`), résolution de secours `proc_pidpath` → `.app/Info.plist` pour `--bundle-id` sur les processus lancés par binaire (ex. Playwright `channel="chrome"`), et capture/restitution exacte du focus et de l'écran actif avant lancement (`returnFocusWindowID` / `lastObservedFocusedWindowID`) en mode `--no-follow`.
  - `roadie query state --json` et `roadie query stages --json` exposent `position` (`1..N`, ordre du rail aligné avec `stage list` et `stage assign-position`) et `isActive` (`Bool` par écran/desktop) sur chaque `AutomationStageSnapshot`.
- Modules activables, saut dans les dialogues Ouvrir/Enregistrer, OCR local Apple Vision au mot exact, profils matériels d'écrans et export/import portable (Specs 168–171) : saut direct de dossier dans les panneaux macOS `NSOpenPanel`/`NSSavePanel` y compris feuilles XPC sandboxées (`launcher.file_dialog_jump`, `FileDialogJumpService`, favoris `Desktop`/`Downloads`/`Documents`/`Nextcloud` + projets/récents en tête et filtrés dès la saisie, garde anti-écrasement du champ `Save As`, verbe `.useInFileDialog`, zéro polling) ; OCR 100 % local Apple Vision sur la recherche à l'écran (`experimental.app_targets.ocr_fallback = false` par défaut, seuil `ocr_fallback_threshold = 0` par défaut pour compléter l'AX sur toutes les fenêtres visibles, capture ScreenCaptureKit sans ombres portées `ignoreShadowsSingleWindow = true` + `scalesToFit = true`, surlignage et clic **au mot exact** via `VNRecognizedText.boundingBox(for:)` et `ScreenSearchOCRWordMap`, mesuré à ~`11–35 ms` à chaud / ~`89 ms` et ~`200 Mo` RAM au 1er appel, `0 Mo` quand désactivé) ; profils d'écrans topologiques (`tiling.display_profiles_enabled = false` par défaut, `roadie profile list|save|match|delete`, protection 60 s anti-écrasement) et export/import JSON portable (`roadie config export|import [--dry-run] [--force]`, chemins `~`, validation préalable et backup auto, sans secrets ni presse-papiers) ; carte centrale **Modules activables** dans **Paramètres > Général** (`RoadieModuleCatalog`, `SettingsModulesCard`, persistance d'affichage multi-catégories dans `SettingsViewModel`), historique des 20 dernières saisies du lanceur parcourable par flèches `↑`/`↓` depuis le haut de la barre (`launcher.history_arrow_navigation`) et bilan d'accueil `roadie onboarding [--json]`.
- Onglets universels par tuile / colonne, étanchéité `scrolling` multi-écrans et premier placement pré-AX fiabilisé (Spec 167) : extension des piles d'onglets par tuile/colonne (`LayoutTabSlots` + `PersistentStage.groups`) aux modes `scrolling` (colonnes à onglets façon Niri), `masterStack` et `bsp` en plus de `spatialBsp` (barres multi-onglets `StageTabBarController`, empilement `⌥ Option` n'importe où sur la cible via lecture HID `CGEventSource.flagsState` et aperçu turquoise conservé même en `drop_preview = "real"`, support `groupMutation` dans `ModifierWindowRuntime`, dépôt direct sur barre, glisser-sortir, `roadie tab next|prev|stack|unstack|move`, menu clic droit barre de titre) ; étanchéité stricte des jointures inter-écrans en mode `scrolling` (`scrollingClipsLeft`/`scrollingClipsRight` avec topologie complète `allDisplays`, zéro débordement ni aspiration vers l'écran voisin, découpage 1D sur la portion visible en glisser-déposer et butée en fin de ruban pour les gestes `allowCrossDisplay: false`) ; reprise rapide `ax_ready_retry` et protection anti-dérive sur échec pré-AX au premier placement d'applications lentes (ex. `iTerm2`) en modes non-arbre.
- Capture native `⌘ Tab` / `⌘ Maj Tab` pour le sélecteur de fenêtres (`WindowSwitcherHotkeyRegistry`) : interception directe par `CGEventTap` (remplacement du raccourci macOS sans BetterTouchTool ni AltTab) dès qu'un profil `[[switcher.shortcuts]]` utilise `hotkey = "command+tab"` avec `trigger_source = "roadie"`, tout en préservant l'usage optionnel de BTT/Karabiner/CLI.
- Fluidité 120 Hz, gestes trackpad, raccourcis autonomes, scratchpad au reboot et distribution 1-clic (Spec 166) : horloge adaptative jusqu'à 120 Hz ProMotion (`EffectAnimator`, `FrameTransitionRuntime`), glissement fluide à ressort position-seule en mode `scrolling` (`tiling.scrolling_smooth_scroll`) piloté par balayage 3/4 doigts au trackpad et `⌥ Option + molette` (`tiling.scrolling_trackpad_gestures`, `tiling.scrolling_trackpad_fingers`), geste trackpad 4 doigts haut/bas pour la Vue d'ensemble (`overview.trackpad_gesture`, sans BetterTouchTool), préréglages de raccourcis clavier 100 % autonomes (`standard`, `vim`, `minimal` via `roadie shortcuts`, `roadie config init`, Lanceur et Paramètres > Raccourcis avec migration optionnelle 1-clic depuis BTT tout en préservant BTT/Karabiner), action « Transformer en scratchpad / Retirer du scratchpad » dans le menu clic droit barre de titre, politique de survie du scratchpad au redémarrage (`tiling.scratchpad_reboot_policy` : `reattach_or_relaunch` par défaut façon Pyprland, `reattach` ou `ephemeral`), et distribution 1-clic (`Casks/roadie.rb`, `scripts/generate-cask`, `scripts/install-release.sh`, `.github/workflows/release.yml`, sans notarisation Apple).
- Tuiles à onglets intégrées dans `spatialBsp` (Spec 165) : empilement d'onglets par tuile BSP (`⌥ Option` au centre ou dépôt sur barre d'onglets), réordonnancement horizontal, détachement par glisser-sortir vers `DropPreviewController`, `roadie tab next|prev|stack|unstack|move`, commandes lanceur et menu contextuel de barre de titre.
- Layouts avancés Onglets & Ruban défilant (Spec 164) : nouveaux modes `tabbed` (`TabbedLayoutStrategy` + barre d'onglets flottante cliquable `StageTabBarController`, `tiling.tabbed_bar_height`) et `scrolling` (`ScrollingLayoutStrategy`, ruban horizontal centré sur le focus, `tiling.scrolling_column_width`), navigation `focus`/`move` et `layout width`, sélecteur de mode dans le menu contextuel du NavRail, CLI `roadie mode tabbed|scrolling` et commandes lanceur.
- Presse-papiers sécurisé & Snippets locaux (Spec 163) : historique local protégé par permissions POSIX `0o600` (`[clipboard]`, filtrage strict Concealed/Transient/AutoGenerated et gestionnaires de mots de passe, recherche `cb`/`clipboard` dans le lanceur et CLI `roadie clipboard list|search|copy|pin|delete|clear`), et snippets locaux avec variables dynamiques mono-passe `{date}`, `{time}`, `{datetime}`, `{clipboard}`, `{cursor}` (`[snippets]`, `[[snippets.items]]`, recherche `snip`/`snippet`, CLI `roadie snippet list|expand` et auto-expansion clavier optionnelle désactivée par défaut).
- Scratchpad flottant, Dim Inactive et Scènes de travail enrichies (Spec 162) : `roadie scratchpad assign|toggle|show|hide|release|list` avec protection hors tuilage, commande lanceur et repli sur `action.scratchpad` (`tiling.scratchpad_enabled`), assombrissement léger traversant aux clics des fenêtres tuilées inactives (`fx.dim_inactive.enabled` et `fx.dim_inactive.opacity`, désactivé par défaut), et scènes de travail enrichies (`roadie project save --url/--app/--note`, `roadie project info`, lancement automatique des applications manquantes et ouverture des URLs/dossiers).
- Quick Wins Switcher & Lanceur (Spec 161) : touches d'action directe dans le sélecteur (`W/Q/M/H/S` avec nouvelle action `.summon`, et filtres rapides `A` application / `D` écran, réglable via `switcher.action_keys_enabled`), convertisseur hors ligne unités/bases/fuseaux horaires (`experimental.target_mode.calc_conversions`), pipette de couleur native `NSColorSampler` (`color` / `couleur`), sélecteur d'émojis et typographie FR/EN (`:…` / `emoji …`, `experimental.target_mode.emoji_picker`) et minuteur/Pomodoro local (`timer` / `pomodoro` + `roadie timer`, `experimental.target_mode.timer_enabled`).
- Quick Wins WM & NavRail (Spec 160) : `roadie window close [WINDOW_ID]` (activé en CLI, lanceur et menu contextuel du rail), `roadie window gather-app` (rassemblement atomique des fenêtres d'une même application dans la stage active), `roadie layout rotate 90|180|270` et `roadie layout mirror x|y` sur l'arbre BSP, suivi curseur `focus.mouse_follows_focus` étendu aux bascules de stage et d'écran, et mise en valeur + infobulle dynamique au survol des icônes d'applications du NavRail.
- Maintenabilité et hygiène Swift 6 (Spec 159) : extraction de `StageFocusRecallService` (unification des branches de focus/rappel de `StageCommands.switchDisplay`), découpage modulaire de `Config.swift`, `TargetOverlayPresenter.swift` et `LayoutMaintainer.swift`, migration de 5 primitives de synchronisation vers `OSAllocatedUnfairLock` / `Sendable` strict, et zéro avertissement de compilation sur `Sources/` et `Tests/`.
- Performance et mémoire (Spec 158) : écritures AX parallélisées par application (`AXWindowFrameWriter.setFrames`), réutilisation en place des cartes `StageCardView` et en-têtes dans `RailPanel.render`, cache d'icônes unifié `SharedAppIconCache` à éviction progressive et court-circuit sans BFS, purge explicite du cache de fond d'écran et des tampons CoreImage à la fermeture de la vue d'ensemble (`OverviewWallpaper.purge()`), réutilisation des encodeurs/décodeurs JSON sur les chemins chauds (`JSONPersistence`, `CommandSocketServer`).
- Rail de navigation : rangée horizontale d'icônes des applications présentes dans chaque stage (conservant la bordure blanche plein écran natif et les coins blancs zoom), réglable via `fx.rail.show_app_icons_row` (activé par défaut).
- Écrans et stages : `roadie display swap [N|left|right|up|down]` échange les stages actives de deux écrans en une touche ; `roadie stage prune-empty` nettoie les stages vides non nommées en un clic ; ces deux actions et « Égaliser les proportions » (`balance`) sont accessibles depuis le menu contextuel du rail et le lanceur.
- Picture-in-Picture : maintien automatique en flottant des vidéos incrustées (`com.apple.PIPAgent` et navigateurs), réglable via `tiling.float_picture_in_picture` (activé par défaut, surchargeable par une règle `action.manage = true`).

## 0.14.0 - 2026-11-10

- Licence Apache-2.0, notices des dépendances incluses dans l'application.
- Section `[launcher]` compatible avec l'ancienne section ; priorité par clé, édition et reset sans résurrection.
- Tests de configuration étendus aux optionnels et tableaux ; transport HTTP et suffixe dirty vérifiés.
- CI strictement manuelle ; anciens diaporamas de preuve archivés hors du dépôt courant.


- Mises à jour : `roadie update check` indique si une version plus récente est publiée.
  C'est le seul appel réseau de Roadie ; il part seulement quand tu lances la commande.
  Rien n'est téléchargé ni installé.

- Terminal : `roadie completion zsh` écrit la complétion des commandes pour zsh. Mise en service :
  `source <(roadie completion zsh)` dans `~/.zshrc`, après `compinit`.
  Développement : `make coverage` mesure la couverture des tests.

- Journal : Roadie n'écrit plus la position de chaque clic gauche (`drag.real_press`,
  `drag.real_router_press`).

- Cibles à l'écran : une réponse d'accessibilité d'un type inattendu est maintenant ignorée.

- Version : `roadied --version` et `~/.roadies/daemon-status.json` indiquent le commit du build
  installé, par exemple `roadied 0.13.0 (0b7de36b)`. Le DMG lit sa version dans le code.

- Glisser et resize natifs : le fond transparent de Notification Center ne masque
  plus les fenêtres après un redémarrage ; les vrais panneaux restent bloquants.

- Glisser entre écrans : un zoom Roadie déjà présent ne fait plus annuler le geste.
  Les clics AppKit livrés deux fois sont filtrés avant l'effacement de l'aperçu.
  Les annulations du suivi direct indiquent leur raison dans le journal.
  Ctrl + glisser conserve le geste quand seul le focus change d’écran ;
  les changements de géométrie continuent de l’annuler.

- Copie du contenu sous le pointeur pendant le glisser, avec visibilité et taille réglables. Reprise du glisser réel après une qualification tardive.

- Transitions de stages : sens vertical cohérent avec la navigation et l'ordre du rail.
  Deux captures temporaires rendent le mouvement complet malgré le bord supérieur macOS.
  Les vraies fenêtres sont placées une fois ; le focus attend la fin du mouvement.
  Les délais de capture sont bornés, avec bascule directe en cas d'attente.

- Finder : ⌘E global dans la configuration BetterTouchTool du poste ouvre ou ramène
  une fenêtre dans la stage sous la souris, même vide et avec le clavier sur un autre écran.
  Commande réutilisable : `roadie launch /System/Library/CoreServices/Finder.app --here --mouse`.

- Placement : les résultats finaux des animations alimentent les protections contre
  les échecs répétés et les diagnostics par fenêtre. Le relevé périodique et celui
  de la barre attendent les applications hors du fil de l’interface ; les demandes
  et les annulations restent contrôlées à la reprise.

- Cmd+Tab : une acquisition temporairement indisponible ne produit plus une fausse
  liste vide. Ouverture et rechargement partagent les mêmes reprises bornées ;
  en cas d’échec durable, un message distinct propose Tab pour réessayer.

- Premier placement des nouvelles fenêtres tuilées : rejoindre la destination
  avant d'ajuster la taille, pour éviter un agrandissement sur l'écran d'origine.
  Vérifié sur dix ouvertures iTerm2 ; la première surface créée par macOS et de
  courts ajustements de taille à destination peuvent encore être visibles.

- Effets réglables dans Paramètres > Effets : profils, courbes, durée, intensité et
  ressort, avec aperçu local. Les réglages Roadie sont indépendants de macOS.
- Destination de glisser au choix : contour ou vraie fenêtre avec remise en page
  réelle du contenu. Le suivi des voisines reste indépendant. Échap restaure.
  Qualification des titres Firefox, Electron et Chrome renforcée ; la capture du
  glisser natif permet aussi la vraie destination entre écrans.

- Les voisines prennent leur future place pendant un glisser sur le bureau depuis
  un titre ou le rail. Réglage immédiat dans Tuilage : `live_drag_preview`, activé
  par défaut ; désactivé, conserve le fantôme seul. Annuler restaure les voisines.

- En `spatialBsp`, les voisines suivent les bords et coins natifs pendant le geste,
  sans poignée requise. La fenêtre saisie reste sous contrôle de macOS ; les
  proportions sont enregistrées au relâchement. Les écritures des voisines passent
  en arrière-plan par application et gardent la dernière cible en attente.

## 0.13.0 - 2026-10-30

### Nouveautés

- Maj seule recule d'une carte dans Cmd+Tab et Option+Tab, comme dans AltTab (Maj + Tab inchangé).
- Nombre de zones de clics par fenêtre réglable pour chaque application (`[[switcher.zone_clicks_per_app]]`) ;
  les autres gardent la valeur globale.

## 0.12.0 - 2026-10-30

### Nouveautés

- Actions d'Alfred dans la barre : sur un ou plusieurs fichiers (copier, copier ou déplacer vers un dossier, en
  remplaçant ou non, ouvrir avec, e-mail, corbeille, alias, fenêtre d'informations du Finder, étiquettes,
  parcourir, terminal, contenu d'un paquet), sur un texte tapé ou sélectionné (copier, web, adresses extraites,
  e-mail, grand texte), sur un onglet (fermer, copier l'adresse, nouvelle fenêtre) et sur une application
  (relancer, quitter les autres, épingler dans Apps). Actions universelles des workflows sur textes et adresses.
- ⌘, ⌥ et ⌃ + Retour réglables dans Paramètres > Recherche.
- `menu …` : éléments des menus de l'application active ; commandes mode sombre, captures d'écran et raccourcis
  de l'app Raccourcis.
- Workflows : Commande système, Commande Musique, Recherche dans le dictionnaire, Filtre des applications
  ouvertes ; tâches d'automatisation téléchargées à leur première utilisation.
- Nouveautés annoncées d'Alfred 6 : grille `apps` par catégorie, navigateur SF Symbols (`symbols`), thèmes de
  barre Glassy Dark et Glassy Light, styles des fenêtres de workflow, tableaux Markdown dans la vue Texte.
- Fenêtres flottantes : décalées hors du rail à leur ouverture (`floating_avoid_rail`), et place retenue,
  position et taille, pour les lignes ou règles où « Retenir la place » est coché (`remember_frame`).
- Recherche à l'écran séparée du lanceur : `screen_search_hotkey` (Capslock + F) ou `roadie targets screen`
  ouvre la barre sans liste, avec les seules étiquettes des éléments visibles.
- Fautes de frappe rattrapées (`typo_max_errors`) : à l'écran sans correspondance exacte, et dans une section
  « Vouliez-vous dire » du lanceur, toujours après les correspondances exactes.
- `launcher_on_screen` : le lanceur peut ne plus lire les éléments à l'écran.
- Zones récentes : les endroits cliqués (recherche à l'écran et clics ordinaires), avec leur photo, dans un
  profil du sélecteur `source = "zones"` (⌥Tab chez l'auteur), avec le comportement complet de ⌘Tab ; valider
  ramène la fenêtre, même dans une autre stage ou sur un autre bureau, et clique l'endroit. 20 zones, 24 heures,
  3 zones de clics par fenêtre, réglables.
- Cartes du sélecteur : au survol, × ferme la fenêtre ou retire la zone, sens interdit exclut l'application du
  sélecteur ou de ses zones de clics (`zone_click_excluded_bundles`).

### Corrections

- Une vue Texte de workflow sans champ de saisie faisait planter Roadie (exception de mise en page).
- `roadie window explain 0` arrêtait le daemon : un numéro de fenêtre invalide est refusé.
- Le verbe choisi à l'étape des verbes n'est plus compté après la fermeture de la barre.
- Clic sur un élément à l'écran refusé juste après la barre (l'accessibilité la voyait encore au premier
  plan) : la fenêtre visée en haut de la pile suffit désormais.
- Maj + étiquette envoyait un Maj + clic (la touche encore tenue) : un clic simple ne porte plus de touche.

## 0.11.1 - 2026-10-29

### Corrections

- Les actions des workflows (Run Script, Run NSAppleScript, tâches d'automatisation, raccourcis)
  ne sont plus arrêtées après 10 s (30 s pour un raccourci) : elles vont à leur terme, comme dans
  Alfred. Les filtres gardent leur délai de 10 s.
- Les commandes système de la barre attendent jusqu'à 10 minutes (mot de passe de « Reconstruire
  l'index Spotlight », confirmation d'une fermeture de session) et signalent un échec par une
  notification ; une annulation reste silencieuse.
- Paramètres : une clé sans valeur suivie de la même clé avec une valeur n'est plus affichée ;
  elle est refusée comme doublon, comme à l'écriture.
- Choix d'un onglet de Firefox : parcours en temps linéaire.

## 0.11.0 - 2026-10-29

### Nouveautés

- Interface entièrement traduite en anglais et en français : paramètres, rail, menus, sélecteur, vue d'ensemble,
  messages de validation et de santé. Langue réglable dans Paramètres > Général (`[interface] language` : `auto` par
  défaut, `fr`, `en`) ; un changement relance Roadie.
- La barre, le sélecteur de fenêtres et la vue d'ensemble suivent la langue de macOS (anglais ou français) ; les verbes,
  commandes système et bureaux se trouvent dans les deux langues (`close` ou `fermer`). Captures de la documentation en
  anglais par défaut, en français dans `docs/assets/screenshots/fr/`.
- Fenêtres toujours flottantes par leur titre (`[[exclusions.floating_windows]]`, Paramètres > Règles, menu Fenêtre) :
  `# Reminder` fait flotter les rappels de Thunderbird sans faire flotter Thunderbird. `roadie window explain` dit
  pourquoi une fenêtre est tuilée. Critères de taille jugés sur le premier cadre de la fenêtre.
- Documentation : README FR/EN refait autour du gestionnaire de fenêtres et du lanceur, guides « Lanceur et workflows
  d'Alfred », captures dessinées avec des données d'exemple (`Spec124DocScreenshotsTests`).
- Barre plus rapide sous forte charge : recherche préparée, icônes réduites en fond, Spotlight hors du fil principal ;
  documents déjà ouverts affichés tout de suite et gardés devant les fichiers jamais ouverts ; mesure `launcher.timing`.
- Sélecteur : seulement les fenêtres, sans titre, résumé ni aide des touches ; recherche, Actions et refus d'action restent quand ils sont montrés.
- Sélecteur : icône de l'application à gauche du titre, affichée par défaut, taille automatique ou réglable (`app_icon`, `app_icon_size`).
- Workflows : boutons d'Alfred Remote appelés par `roadie workflow trigger`, cache des Script Filters (`cache.seconds`).
- Barre : mots-clés `open` et `find`, types de fichiers et dossiers écartés réglables, séparateur et milliers du calcul,
  barre de défilement, 17 recherches web fournies, commandes « Recharger les applications » et « Reconstruire l'index Spotlight ».
- Workflows : vues Image et PDF d'Alfred, dans une fenêtre d'aperçu.
- Workflows : vue Texte d'Alfred (texte, texte modifiable ou Markdown, script relancé par une saisie), dans une fenêtre.
- Verbe « Documents récents… » d'une application : ses 20 derniers documents (macOS, ou la liste d'Office), ouverts avec elle.
- Réglages dans la barre : pages et réglages des Paramètres de Roadie, panneaux des Réglages Système ; ⌘, ouvre les Paramètres.
- Historique des navigateurs dans la barre (`web_history_days`, 90 jours) : pages déjà vues de Firefox, Safari et Chrome.
- Fichiers : `in mots` cherche dans le contenu, `tags étiquette` par étiquette du Finder (mots-clés réglables) ;
  OneDrive, Dropbox, Google Drive et iCloud Drive sont aussi cherchés.
- Grille des workflows : tuiles carrées, en portrait ou en paysage selon le réglage d'images du workflow (`imageaspect`).
- Verbes de la barre : après Tab, les plus choisis pour un type d'objet passent en tête (`learn_verb_order`).
- Calcul dans la barre : Retour copie toujours le résultat et peut aussi ouvrir Calculette (ou revenir à sa
  fenêtre), réglage « Calcul : ouvrir aussi Calculette » dans Paramètres > Recherche (`calc_opens_calculator`).
- Rail : clic droit sur une stage > « Supprimer la stage », nommée ou non, dès qu'elle n'a plus de fenêtre.
  La raison s'affiche quand la suppression est impossible (stage active, fenêtres, écran absent).
  `roadie stage delete` suit la même règle : les fenêtres fermées gardées en mémoire ne bloquent plus.
- Thèmes de la barre à la manière d'Alfred : les neuf thèmes d'Alfred avec leurs couleurs, polices et flou,
  thèmes exportés d'Alfred lus tels quels, thème du mode sombre, nombre de résultats montrés.
- Barre déplaçable à la souris, place retenue (double-clic : place par défaut) ; place par défaut en bas,
  au centre ou en haut ; écran de la souris, de la fenêtre active ou principal.
- `> commande` : lancée dans Terminal, iTerm, Ghostty, Warp, kitty, WezTerm ou Alacritty.
- Signets de Firefox (tous les profils, étiquettes, mots-clés, icônes), Safari et Chrome dans la barre ;
  onglets ouverts de Firefox trouvés et choisis.
- Commandes système (verrouiller, suspendre les écrans, tout quitter, corbeille, son, redémarrer…),
  verbe « Forcer à quitter », ⌘L grand texte, ⌘⎋ ferme, ⌫ remonte d'un dossier, tri des dossiers,
  dossiers d'applications ajoutés, apprentissage réglable (`roadie launcher reset`), calcul avancé complet.
- Paramètres > Raccourcis : tous les raccourcis réunis et réglés par appui sur les touches (barre, grille,
  sélecteur, raccourcis globaux). Les commandes `roadie …` de BetterTouchTool y figurent, chacune prise en
  charge par BetterTouchTool, par Roadie (`[[shortcuts]]`) ou par personne. Conflits avec BTT signalés ; une
  touche de la barre peut mettre en pause le raccourci BTT tant que la barre est ouverte (`btt_pause_keys`).
- Paramètres : la recherche filtre la colonne de gauche (catégories trouvées, puis leurs réglages) et trouve
  aussi les commandes ; résultats affichés au fil du défilement, valeurs lues en un seul passage.

- Présentations des résultats : liste, grille ou grandes tuiles pour un workflow, un dossier exploré ou les
  fichiers d'une recherche ; ⌘G (réglable) ou le chip à droite de la barre ; choix retenu par source.
- Barre vide : « Souvent ici » et « Recherches récentes » s'activent ou se retirent, avec leur
  nombre de lignes (3 par défaut), dans Paramètres > Recherche.
- Grille : texte d'attente (« Loading… » ou celui du workflow) pendant que son script tourne ; les
  workflows qui ouvrent une adresse web amènent aussi au navigateur.
- Recherche web : un `^` en tête est retiré (`^claude` cherche « claude », en tête de liste) et Roadie
  va à la fenêtre du navigateur qui reçoit la recherche, dans sa stage. Grille : ordre appris à l'usage
  quand le workflow le demande.
- Ordres à Alfred traduits : un script de workflow qui s'adresse à Alfred (AppleScript, JavaScript,
  `osascript` d'un script shell) est servi par Roadie sans ouvrir Alfred (barre, déclencheur, réglages
  gardés dans `~/.roadies/workflows-settings/`, dossier, version) ; la fiche liste ces ordres.
- Grille des workflows : une brique Grille d'Alfred ouvre la barre en tuiles (System Settings
  Explorer), colonnes réglées par le workflow, ← → ↑ ↓, filtre, Retour vers la suite du schéma ;
  déclencheur externe sur une brique quelconque (`inboundconfig`, Alfred 5.5).
- Sélection multiple dans le lanceur : ⌥↑ ⌥↓ ⌥← ⌥→ ⌥⌫ réunissent applications, fenêtres et fichiers,
  un seul verbe agit sur tous (nouvelle stage créée une fois) ; « Annuler » remet tout le lot.
- Web dans le lanceur : adresse tapée ouverte (ou dans une stage, nouvelle fenêtre placée), recherches
  par mot-clé (`yt chat`, table `web_searches`), section « Web » de repli, historique des saisies
  (reprise sous 5 minutes, recherches récentes, `roadie launcher history [--clear]`).
- Workflows Alfred, étape 2 : déclencheurs externes et raccourcis (`roadie workflow run|trigger`,
  `list --hotkeys` pour BetterTouchTool), actions sur fichier en verbes, recherches de repli, filtres
  de liste et de fichiers, tâches d'automatisation officielles (`roadie workflow tasks update`),
  touches simulées, grand texte, Terminal, Raccourcis Apple, dialogues.
- Workflows au format d'Alfred dans le lanceur : mots-clés et Script Filters des workflows installés
  dans Alfred ou dans `~/.config/roadies/workflows`, schéma suivi (scripts, conditions, utilitaires,
  copie, notification…), touches par ligne ; `roadie workflow list|check|install|remove`.
- Calculatrice dans le lanceur : un calcul tapé (`12*4,5`, `=sqrt(2)`) donne son résultat en
  tête, Retour le copie. Avec Maj pour les raccourcis 1 à 9, Maj + chiffre écrit le chiffre dans
  un calcul (AZERTY).
- Chemins tapés : `~/Doc` ou `/Applications/` liste le dossier, Tab complète, Retour ouvre comme un
  fichier ; le mode commande `/` reste prioritaire.
- Lanceur dans la barre de recherche (Capslock + F) : les applications installées
  rejoignent les fenêtres, stages, bureaux et cibles à l'écran, groupées en sections
  avec leur icône. Correspondance par initiales, classement qui apprend vos choix.
  Retour va à la fenêtre d'une application déjà ouverte, dans sa stage et son bureau,
  ou ouvre l'application.
- Verbes et destinations du lanceur : Tab sur une ligne ouvre ses verbes (ouvrir dans
  une stage, envoyer une fenêtre vers une stage, un bureau ou un écran, déplacer une
  stage ou un bureau, réunir les fenêtres d'une application, masquer, quitter…).
  « Nouvelle stage » crée la stage visée. `fire`, Tab, `perso`, Retour ouvre Firefox
  dans la stage Perso.
- Liste du lanceur plus lisible, à la manière d'Alfred : grandes icônes, nom puis
  détail sur deux niveaux (emplacement pour une application fermée), sélection en
  couleur d'accent avec le rappel des touches. L'icône suit la taille du texte
  (deux fois la hauteur du nom), le nom est en graisse normale, les fenêtres
  montrent l'icône de leur application et les symboles sont posés sur une tuile.
- Documents et onglets ouverts dans la recherche, même cachés : Retour va à la fenêtre et
  sélectionne l'onglet (Chrome, Brave, Edge, Safari ; Firefox non couvert).
- Barre vide utile : revenir, annuler le dernier déplacement (`roadie undo`), rouvrir une
  fenêtre fermée dans sa stage, applications souvent choisies ici ; règles proposées après
  trois déplacements semblables, signalées par « 💡 » dans la barre (⌘R).
- Projets : une stage nommée se garde (fenêtres, documents, adresses, disposition) et se
  rouvre telle quelle, même après un redémarrage ; `roadie project save|open|list|delete`.
- Phrase complète en français ou en anglais (`fire perso gauche`) ; ⌘S garde une action en
  abréviation et donne la commande `roadie launch … --position …` pour BetterTouchTool.
- Aperçu actif du lanceur : pendant le choix d'une stage, les vraies fenêtres prennent leur
  future place, un fantôme marque la fenêtre à ouvrir ; Échap restaure tout.
- Fichiers et dossiers dans le lanceur (Spotlight), recherche rapide avec une espace, un
  fichier déjà ouvert mène à sa fenêtre, sinon il s'ouvre dans la stage de son dossier ;
  Montrer dans le Finder, Quick Look (⌘Y), copie (⌘C) ; `roadie launch CHEMIN`.
- Le classement du lanceur tient compte de la stage active ; les fenêtres montrent leur
  vignette réelle avec la pastille de leur application.
- Touches du lanceur : ⌘, ⌥ et ⌃ + Retour ouvrent dans une nouvelle stage, amènent ici
  ou cherchent sur le web, annoncés sur la ligne tant que la touche est tenue ; ⌘1 à ⌘9 ;
  → ouvre les verbes ; Capslock + Maj + F et `roadie targets actions` ouvrent les verbes
  de la fenêtre active.
- Flotter ou tuiler cette fenêtre, ou toujours toute l'application, depuis la barre et le
  menu Fenêtre ; une seule règle par application garde aussi l'affinité d'ouverture.
- Maj + étiquette choisit de nouveau une cible à l'écran dans la barre de recherche ;
  le champ natif écrivait une majuscule.

### Corrections

- Audit de la base de code (session 093) : fichiers du lanceur remplacés d'un bloc (historique, classement,
  alias, projets), écritures concurrentes protégées, erreurs de création de règle et des choix « Plus tard »
  ou « Jamais » signalées au lieu d'un faux succès, calculs et workflows bornés. Rapport :
  `audits/2026-10-27/session-2026-10-27-codebase-01/`.
- Après Échap, le clavier revient à l'élément de la fenêtre clé qui l'avait (session 098).
- Sélecteur : Cmd+Tab passe d'un plein écran natif au bureau ordinaire et revient, au lieu de
  « Action refusée par l'application » et d'une liste vide (réglage macOS « passer à un espace avec des
  fenêtres ouvertes pour l'application » requis, ADR 020).
- ⌘L (grand texte) ne faisait rien : un raccourci global de BetterTouchTool (`roadie focus right`) prenait la
  touche avant la barre. La touche se change, ou BTT se met en pause pendant la barre (Paramètres > Raccourcis).
- Paramètres : la première lettre d'une recherche prenait jusqu'à 4,6 s ; environ 0,2 s.
- Le tilde (⌥N) et les accents tapés par touche morte ne sont plus effacés par la barre.
- Barre vide : « Revenir » propose la fenêtre vue avant la fenêtre en cours, plus la fenêtre en cours.
  Après Échap, l'application restée au premier plan retrouve le clavier (zone de saisie de T3 Code).
- Lanceur : la touche des raccourcis 1 à 9 se choisit (`pick_modifier` dans
  `[experimental.target_mode]`, ou Paramètres > Raccourcis) : Commande par défaut, ou Maj,
  Option, Contrôle. Le rappel à droite des lignes suit (« ⇧2 »).
- Lanceur : les lettres des fenêtres, stages et bureaux sont dans une pastille à droite
  (« ⇧K »), une seule lettre par ligne, dans l'ordre affiché. Maj + la lettre ouvre la
  ligne, comme ⌘1 ; une autre majuscule s'écrit normalement. Barre vide : aucune lettre.
- Lanceur : une fenêtre choisie sur un autre bureau ou dans une stage cachée s'affiche avec
  son bureau et sa stage (avant, seule l'application passait devant). Les badges à l'écran
  ne marquent plus les fenêtres invisibles.
- Une fenêtre qui s'ouvre reste sur l'écran actif, même quand macOS l'affiche d'abord
  sur l'autre écran (stages en mode bsp).
- Une fenêtre qui refuse une largeur trop petite (T3 Code, 840 points au minimum) et ses
  voisines ne bougent plus toutes les 30 secondes.
- Une fenêtre qui accepte une taille puis revient d'elle-même à la sienne (émulateur
  Android) n'est plus réécrite à chaque passe de contrôle.
- Une fenêtre fermée que son application garde en mémoire (réglages d'AlDente) quitte
  sa stage ; la stage ne paraît plus occupée et ses bascules ne l'attendent plus.

## 0.10.0 - 2026-10-25

### Nouveautés

- Aperçu en direct des déplacements dans la vue d’ensemble : bureaux, stages et
  cartes glissent pour faire de la place, l’élément déplacé apparaît en fantôme à sa
  future place. Le trait d’insertion disparaît. Une fenêtre glissée sur une stage
  l’entoure, avec elle, d’un seul contour bleu.
- Déposer dans le vide crée le contenant : une fenêtre lâchée dans la zone vide d’un
  bureau crée une stage ; une fenêtre ou une stage lâchée sous le dernier bureau d’un
  écran crée un bureau.
- La vue d’ensemble est centrée en hauteur.

### Corrections

- Une fenêtre qui accepte un instant la taille demandée puis revient d’elle-même à la
  sienne (émulateur Android) ne change plus de taille en boucle.

## 0.9.0 - 2026-10-25

### Nouveautés

- Réordonnancement des bureaux dans la vue d’ensemble : glisser la puce d’un bureau
  entre deux autres bureaux du même écran, ou avant le premier, l’insère à cette
  place et renumérote les bureaux comme dans Mission Control.
  Stages, fenêtres, nom, épinglages et historique suivent le bureau ; aucune fenêtre
  ne bouge. Même opération en CLI : `roadie desktop move N POSITION`.
- Déplacement des stages et des fenêtres dans la vue d’ensemble : la puce de stage
  d’une carte se glisse entre deux stages, dans son bureau ou un autre bureau ; une
  carte se glisse sur une autre stage pour y envoyer sa fenêtre.
- Glisser d’un écran à l’autre : un bureau y devient un bureau de cet écran, une stage
  ou une fenêtre rejoint la place visée. Les fenêtres passent sur l’autre écran,
  cachées jusqu’à ce que leur bureau et leur stage y soient affichés.
- Noms de stage uniques dans tout Roadie : un renommage vers un nom déjà pris est
  refusé, un workspace configuré ne nomme qu’une stage, et `roadie state heal`
  corrige les doublons hérités sans déplacer de fenêtre.

### Corrections

- Le sélecteur et la vue d’ensemble ne proposent plus une fenêtre fermée que son
  application garde en mémoire sans l’afficher, comme le font certaines applications
  de la barre des menus. Son choix affichait « Action refusée par l’application ».
- Une fenêtre à taille imposée (format verrouillé, comme un émulateur de téléphone)
  ne change plus de taille à chaque changement de stage ou de fenêtre active : Roadie
  retient un refus répété et ne redemande plus la même taille.

## 0.8.0 - 2026-10-24

### Nouveautés

- Vue d’ensemble des écrans, bureaux et stages, sur une seule page et sans
  défilement : Archipel (écrans en colonnes) ou Baies (écrans en bandes), une
  grille de cartes de même taille par bureau, au format 16:10, avec la stage de
  chaque fenêtre en puce. Fond d’écran de l’utilisateur flouté (0–100 %, défaut
  20 %, aperçu en direct dans les paramètres). Loupe qui agrandit le bureau survolé
  de 100 à 250 %. Contour de sélection réglable (couleur, 1–8 points), au départ
  sur la fenêtre active. Captures à la définition des cartes, gardées nettes
  10 minutes pour une réouverture immédiate. CLI `overview show|toggle|hide|status`
  et raccourci interne facultatif ; réglages dans Paramètres > Vue d’ensemble.

- Cinq organisations du sélecteur au choix : colonnes par stage, bureaux en onglets,
  navigation hiérarchique, grille par sections et vue d'ensemble des bureaux.
  Réglage commun ou propre à chaque profil, appliqué sans redémarrage. La grille
  classique, les raccourcis et le comportement au relâchement sont conservés.

### Corrections

- Les fenêtres des stages masquées ne rétrécissent plus après Mission Control. Roadie
  suspend la disposition et la mémorisation des cadres pendant Mission Control, gare
  les fenêtres sans toucher leur taille et reprend une écriture restée sans réponse
  de l’application au lieu d’accepter l’ancienne taille.
- Le sélecteur et la vue d’ensemble partent de la fenêtre au premier plan selon macOS,
  et non de la fenêtre retenue par la stage active du premier écran.
- Captures des fenêtres justes sur les écrans à 1 pixel par point : la fenêtre est mise
  à l’échelle au lieu d’occuper un coin de l’image ; captures d’un lot en parallèle.
- `roadie desktop focus next|prev|last|back|back-and-forth`, documenté dans l’aide et les
  README, est accepté au même titre que `roadie desktop next|prev…` ; l’aide liste les deux formes.
- Présentations du sélecteur rapprochées des maquettes : panneau adapté à l’écran,
  vignettes groupées compactes, icônes et titres sans contexte répété, détail
  avec chemin bureau/stage et aperçu intégral. Largeur des colonnes répartie
  selon leur contenu et cartes spatiales remplies sur toute leur hauteur.
  En mode automatique, recherche d'une disposition sur une page, avec bureaux
  répartis en colonnes si nécessaire et police conservée.

## 0.7.0 - 2026-10-23

### Nouveautés

- Sélecteur de fenêtres intégré aux bureaux, stages et écrans Roadie : recherche,
  navigation aux flèches ou à la souris, grille avec grand aperçu et présentations
  en vignettes, icônes ou liste. La fenêtre choisie retrouve son contexte d'origine.
- Jusqu'à neuf profils : portée, tri, filtres, apparence et comportement au
  relâchement. Raccourcis enregistrés au clavier, gérés par Roadie ou BetterTouchTool ;
  commandes CLI disponibles pour les outils externes, dont Karabiner.
- Plein écran Roadie sans rail, même au survol, sans utiliser le plein écran natif
  macOS. Répéter `roadie toggle fullscreen` restaure la disposition précédente.

### Changements

- Paramètres regroupés par usage, formulaires compacts et alignés, règles
  repliables, onglets pleine largeur et aides défilables. Les contrôles suivent
  la taille de texte choisie, y compris dans une fenêtre étroite.

### Corrections

- Navigation du sélecteur avec les modificateurs maintenus, restauration des
  fenêtres réduites, filtres d'état et actualisation après un échec d'activation.
- Vérification et retour arrière des liaisons BetterTouchTool pour éviter les
  doubles déclenchements lors d'un changement de gestionnaire.

Aucun raccourci global d'ouverture du sélecteur n'est réservé par défaut.
La configuration et les liaisons existantes sont conservées.

[Notes françaises](docs/releases/v0.7.0.md) ·
[English release notes](docs/releases/v0.7.0.en.md) ·
[Comparaison depuis 0.6.0](https://github.com/guthubrx/roadie/compare/v0.6.0...v0.7.0)

## 0.6.0 - 2026-10-21

### Nouveautés

- Poignées réglables entre les groupes du tuilage persistant pour ajuster les
  proportions à la souris, en complément des bords natifs des fenêtres.
- Aperçu des futures positions lors du réordonnancement des stages, avec
  aimantation réglable dans les paramètres du rail.
- Mode flottant pour une fenêtre de la stage courante, via le menu Fenêtre ou
  `roadie toggle floating` ; la même action la remet au tuilage.
- Diagnostic de santé des réglages macOS qui peuvent gêner le tuilage. La
  maximisation Roadie par double-clic de titre est optionnelle, désactivée par défaut.

### Changements

- Les nouvelles fenêtres rejoignent par défaut la stage de l'écran actif Roadie.
  Cette valeur remplace le placement macOS lorsque la préférence est absente ou
  invalide ; les choix explicites `mouse` et `macos` sont conservés.
- Le rail conserve l'ordre choisi et défile dans la zone utilisable de l'écran.
  Sur une carte, le dépôt ajoute la fenêtre à cette stage. En haut, entre deux
  cartes ou en bas, il crée une stage à cet endroit, y compris entre écrans.
- Les stages nommées vides gardent un contour, leur nom et la mention « Vide »
  après le fondu des libellés. Les cartes restent fixes pendant les dépôts.
- Réutilisation des relevés et des cartes : demandes regroupées hors du fil principal pour les
  lecteurs visuels, vignettes mises à jour sans recréer les cartes, caches et
  parcours de recherche et d'arbre de tuilage simplifiés.

### Corrections

- Gestes de redimensionnement conservés malgré les lectures macOS lentes,
  réponses retardées, refus de taille et bordures décoratives JankyBorders.
- Ordre et destinations cohérents entre rail, menus et commandes par position ;
  fermetures confirmées retirées du rail sans attendre la grâce d'absence temporaire.
- Récupération des fenêtres au démarrage sans leur écran d'origine et retour des
  stages à la reconnexion. Réutilisation des emplacements vides compatibles,
  sans fusionner les homonymes ambigus ni remplacer la stage active.
- Édition native macOS dans la barre de recherche et de commandes, sélection des
  suggestions au clavier ou au clic, et fermeture au clic extérieur sans le bloquer.
- Recherche des libellés natifs portés par les enfants, notamment les dossiers Outlook.
- Rappel poursuivi sur les autres fenêtres si la cible préférée manque ; fenêtres
  réduites restaurées avant le focus. Reprises de placement et restauration bornées.

[Notes françaises](docs/releases/v0.6.0.md) ·
[English release notes](docs/releases/v0.6.0.en.md) ·
[Comparaison depuis 0.5.0](https://github.com/guthubrx/roadie/compare/v0.5.0...v0.6.0)

## 0.5.0 — 2026-10-14

### Nouveautés

- **Réglages immédiats** : les valeurs valides s'appliquent pendant la saisie.
  Les marges et espacements déclenchent le retuilage sans validation par Retour.
- **Éditeurs intégrés** : listes, stages, règles et exceptions par écran ou par
  stage se modifient dans la fenêtre. Un éditeur avancé traite les structures
  complexes et permet de réparer une configuration invalide.
- **Typographie personnalisable** : tailles indépendantes pour les paramètres,
  le rail, les lettres, la grille et la recherche. La barre propose aussi des familles
  distinctes pour la saisie et les suggestions, mises à jour dans la barre ouverte.
- **Complétion par Tab** dans la barre de recherche et de commandes : insertion du résultat ou de la suggestion
  sélectionnée, puis parcours des alternatives en mode commande.

### Améliorations et corrections

- Paramètres plus lisibles, modes de tuilage nommés en français et valeur héritée
  `balanced` correctement affichée.
- Barre de recherche et de commandes fixe, bordure fine et compteur compact ; la loupe est retirée.
- Mise à jour des noms de stages dans le rail, sans modifier les noms personnels
  des autres stages ni leurs fenêtres.
- Protection contre l'écrasement d'un changement externe à la sortie d'un champ,
  validation des règles avant écriture et application précise des écarts d'un point.
- Reprises bornées du tuilage, suspendues pendant un zoom ou sur un stage vide.

[Notes françaises](docs/releases/v0.5.0.md) ·
[English release notes](docs/releases/v0.5.0.en.md) ·
[Comparaison depuis 0.4.0](https://github.com/guthubrx/roadie/compare/v0.4.0...v0.5.0)

## 0.4.0 — 2026-10-14

### Nouveautés

- Recherche au clavier dans les fenêtres visibles, avec résultats progressifs.
- Boîte de commandes : suggestions, historique, stages, écrans, signets et diagnostics.
- Fenêtre de paramètres avec catégories, recherche et rétablissement ; commandes
  `/settings` et `/set`. Dans cette version, les listes restent en lecture seule.
- Taille des étiquettes réglable et maximisation réservant la place du navrail.
- Installation sous forme de `Roadie.app` et commandes exécutées par le daemon.

### Tuilage et fiabilité

- Arbre spatial persistant, tuilage réactif et glisser-déposer plus cohérent entre
  stages et écrans ; prise en compte des tailles minimales et de `master_ratio`.
- État enregistré de façon atomique, configuration validée au rechargement et
  restauration des fenêtres masquées après arrêt ou disparition du daemon.
- Corrections du parking des écrans, des transferts, du focus, des cibles, de la
  grille et des macros. Journaux et abonnements fiabilisés, avec signal `events.gap`.
- Installation et redémarrage conservant le certificat disponible ; arrêt des
  composants avant désinstallation et indicateurs de rail et de groupe corrigés.
- Trois parcours coûteux optimisés : appartenances, validation des dispositions
  et rapprochement géométrique. [Mesures et périmètre de validation](audits/2026-10-14/release-performance-024/report.md).

### Migration depuis 0.3.0

- `mutableBsp` et `yabai` deviennent des alias de `spatialBsp`. La migration des
  stages conserve une sauvegarde `stages.json.pre-017`.
- En mode arbre, utiliser `warp` à la place de `layout insert` ou `layout join-with`,
  et `resize` à la place de `layout width`. `layout flatten` équilibre l'arbre existant.
- Les clics vides du rail sont inertes par défaut ; `empty_click_hide_active`
  permet de retrouver l'ancien comportement.
- Vérifier les codes de sortie non nuls dans les scripts. La restauration de
  sécurité est intégrée à `roadied run` et `roadied tiler` ; `restore-safety` ne lance plus de processus.

Validation de cette version : **1 354 tests Swift et 26 tests des scripts**.
Le contrôle ciblé clôture trois constats élevés ; six moyens et six faibles restent ouverts.

[Notes françaises](docs/releases/v0.4.0.md) ·
[English release notes](docs/releases/v0.4.0.en.md) ·
[Comparaison depuis 0.3.0](https://github.com/guthubrx/roadie/compare/v0.3.0...v0.4.0)

## 0.3.0 — 2026-05-25

Runtime modulaire, BSP mutable persistant et premières stabilisations du glisser-déposer.

[Notes archivées](docs/releases/v0.3.0.md) ·
[Release et téléchargement](https://github.com/guthubrx/roadie/releases/tag/v0.3.0)

Les versions antérieures restent disponibles dans
[l'historique des releases](https://github.com/guthubrx/roadie/releases).
