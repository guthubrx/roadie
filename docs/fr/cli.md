# Commandes CLI

Toutes les commandes ci-dessous utilisent le binaire `roadie`. `make install` le place dans `~/.local/bin` ; ajoute ce dossier à ton `PATH`. Depuis les sources, `./scripts/roadie` lance les mêmes commandes avec `swift run`.

Quand le daemon tourne, `roadie` lui envoie chaque commande par le socket `~/.roadies/roadied.sock`. La commande n'a pas besoin de sa propre permission Accessibilité. Si le daemon est arrêté, `roadie` exécute la commande lui-même et a alors besoin de la permission. `daemon start|stop|restart|health`, `doctor`, `permissions` et `config validate` tournent toujours en local.

## Etat et diagnostic

```bash
roadie daemon health
roadie daemon heal
roadie state dump --json
roadie state audit
roadie state heal
roadie metrics --json
roadie doctor
roadie self-test
roadie performance summary
roadie performance recent --limit 20
roadie performance thresholds --json
```

Utilisation typique :

- `daemon health` : verifier que le daemon et l'etat sont coherents. Le contrôle `macos-window-settings` signale en avertissement les réglages macOS qui déplacent les fenêtres à la place de Roadie : Stage Manager, juxtaposition en glissant une fenêtre vers un bord de l'écran ou vers la barre des menus, clic sur le fond d'écran pour afficher le bureau. Le message indique où les désactiver dans Réglages Système. Roadie ne modifie jamais ces réglages.
- `doctor` : rapport complet sur le daemon (en marche ou non), les permissions Accessibilité et Enregistrement d'écran, et la validité de la configuration. Il lit `~/.roadies/daemon-status.json`, que le daemon met à jour régulièrement.
- `--version` : affiche la version. `roadied --version` affiche aussi le commit du build quand il est connu, par exemple `roadied 0.13.0 (0b7de36b)`. Le même commit figure dans le champ `buildCommit` de `~/.roadies/daemon-status.json`.
- `state audit` : detecter doublons, references obsoletes ou scopes casses.
- `state heal` : reparer les incoherences conservatrices, dont les noms de stage en double.
- `metrics --json` : alimenter un script ou un dashboard.
- `performance ...` : lire les interactions recentes depuis le journal, sans instrumentation active du daemon.

## Complétion zsh

```bash
roadie completion zsh
```

La commande écrit un script de complétion pour zsh. Le script propose les commandes de `roadie` et le premier mot qui suit. Pour l'activer, ajoute cette ligne dans `~/.zshrc`, après `compinit` :

```zsh
source <(roadie completion zsh)
```

Le script vient de la table des commandes : une nouvelle commande y apparaît sans autre réglage. Les options comme `--json` ne sont pas proposées.

## Mises à jour

```bash
roadie update check
```

La commande demande à GitHub le numéro de la dernière version publiée et le compare à la version installée. Elle ne télécharge rien et n'installe rien. C'est le seul appel réseau de Roadie : il part seulement quand tu lances cette commande. Aucune donnée personnelle n'est envoyée.

- Code 0 : la version installée est à jour, ou une version plus récente existe. Dans ce cas, la commande affiche son numéro et son adresse.
- Code 1 : la vérification a échoué (pas de réseau, délai de 5 secondes dépassé, réponse inattendue).

## Fenetres et focus

```bash
roadie windows list
roadie windows list --json
roadie focus left|right|up|down
roadie focus back-and-forth
roadie move left|right|up|down
roadie warp left|right|up|down
roadie resize left|right|up|down
roadie window resize [--window ID] --size WxH
roadie window display 2 [--window ID] [--follow|--no-follow]
roadie window desktop 2 --follow
roadie window close [WINDOW_ID]
roadie window gather-app
roadie window reset
roadie window explain [ID]   # pourquoi cette fenêtre est tuilée ou flottante
roadie toggle maximize
roadie toggle fullscreen
roadie toggle native-fullscreen
roadie toggle floating
```

`roadie toggle floating` fait flotter la fenêtre active dans sa stage, hors du tuilage. Relance la commande pour la remettre dans le tuilage. Voir « Fenêtre flottante » dans le guide des fonctionnalités.

`roadie toggle maximize` agrandit la fenêtre active en gardant la bande du navrail visible libre. Relance la commande pour restaurer la disposition. Les voisines de la même stage sont cachées pendant la maximisation. Activer une autre fenêtre de cette stage restaure directement la disposition. Changer de stage conserve le zoom sauvegardé. Avec le masquage automatique, le rail masqué laisse toute la zone utile, comme le plein écran Roadie. Quand il revient au survol ou avec `roadie rail pin`, la fenêtre se redimensionne pour lui laisser la place, sans quitter la maximisation. Le menu de titre propose aussi « Fenêtre → Maximiser / restaurer (garder le navrail) » lorsqu'il est activé.

`roadie toggle fullscreen` utilise toute la zone utile et cache le rail, même au survol, sans activer le plein écran macOS. `roadie toggle native-fullscreen` utilise le plein écran macOS. Les deux modes Roadie peuvent se remplacer directement ; répéter le mode actif restaure la disposition précédente.

Cas d'usage :

- naviguer au clavier entre les fenetres tilees;
- revenir au dernier focus avec `focus back-and-forth`;
- envoyer une fenetre vers un autre ecran ou desktop Roadie;
- reset une fenetre recalcitrante avant de relancer le layout.

## Layout

```bash
roadie mode bsp
roadie mode spatialBsp
roadie mode masterStack
roadie mode tabbed       # alias : tabs, onglets
roadie mode scrolling    # alias : scroll, ribbon, niri, ruban
roadie mode float
roadie layout plan --json
roadie layout apply --yes
roadie layout split horizontal
roadie layout split vertical
roadie layout join-with left|right|up|down
roadie layout insert left|right|up|down
roadie layout toggle-split [left|right|up|down]
roadie layout rotate 90|180|270
roadie layout mirror x|y
roadie layout flatten
roadie layout zoom-parent
roadie layout width next
roadie layout width prev
roadie layout width nudge 0.05
roadie layout width ratio 0.67
roadie balance
roadie tab next
roadie tab prev
roadie tab stack left|right|up|down
roadie tab unstack [left|right|up|down]
roadie tab move left|right
```

Cas d'usage :

- inspecter le plan avant application avec `layout plan`;
- modifier l’arbre enregistré avec `warp`, `resize` ou `layout split`;
- inverser l'orientation locale de deux voisines en `spatialBsp` avec `toggle-split`;
- ajuster manuellement la largeur de la fenetre active avec `layout width`;
- équilibrer l’arbre existant avec `flatten` en `spatialBsp`;
- empiler, parcourir, réordonner et détacher des onglets par tuile ou colonne avec `roadie tab ...` dans `spatialBsp`, `scrolling`, `masterStack` et `bsp`.

Dans `spatialBsp`, `layout insert` et `layout join-with` sont refusés : utilise `warp`. `layout width` est refusé : utilise `resize`. `layout flatten` équilibre l’arbre existant. Les anciennes commandes restent disponibles dans les autres modes compatibles.

## Navrail

```bash
roadie rail status
roadie rail pin
roadie rail unpin
roadie rail toggle
```

Le navrail accepte aussi les interactions souris :

- drag d'une miniature vers une stage;
- drag d'une miniature vers l'espace actif;
- drag d'une fenetre d'application par sa barre de titre vers une stage ou une zone vide;
- glisser une stage avec le bouton droit pour voir sa future place et le nouvel ordre ; relâcher pour appliquer, ou relâcher hors du rail pour annuler ;
- clic droit sur une stage pour ouvrir son menu (renommer, envoyer vers un autre ecran, supprimer une stage sans fenetre).

## Securite et fichiers generes

```bash
roadie config validate --json
roadie config reload --json
roadie restore snapshot --json
roadie restore status --json
roadie restore apply --yes --json
roadie restore unhide-all
roadie cleanup --dry-run --json
roadie cleanup --apply
```

Notes :

- `config reload` valide avant d'appliquer et conserve l'ancienne config si la nouvelle est invalide.
- `restore unhide-all` ramène à l'écran toutes les fenêtres masquées ou parquées par Roadie. Utilise-la après un crash, ou avant de désinstaller Roadie (`make uninstall` la lance pour toi).
- `restore snapshot` et `restore apply` restent disponibles manuellement; le daemon ecrit aussi un snapshot au demarrage/arret propre.
- le daemon remet les fenêtres masquées quand il s'arrête, et un watcher le fait après un crash; `roadied run --yes --no-restore-safety` désactive les deux.
- `cleanup --dry-run` affiche ce qui serait supprime ou rotate avant toute action.

## Agents IA (vision, lecture et attente)

Ces commandes s'exécutent dans le daemon hors du fil principal (`@MainActor`) pour ne jamais ralentir le window manager, et fonctionnent aussi bien sur les fenêtres actives que sur celles parquées dans des stages inactives. Elles sont 100 % locales et désactivables en un clic via `agent.enabled` (`Paramètres > Général > Modules activables`). Les gestionnaires de mots de passe (`KeePassXC`, `1Password`, `Bitwarden`, `Trousseau d'accès`, etc. + `[agent].blocked_bundles`) et tous les champs `AXSecureTextField` sont toujours bloqués.

```bash
# Chercher toutes les occurrences d'un texte (AX + OCR Vision local) avec index 0..N-1 et rectangles relatifs
roadie agent find "écart" --window 42 --json
roadie agent find "écart" --window 42 --source ax|ocr|all --limit 20 --json

# Lire le texte structuré de toute la fenêtre ou d'une zone précise (0 image envoyée au LLM)
roadie agent read --window 42 --json
roadie agent read --window 42 --rect 100,200,500,300 --json
roadie agent read --window 42 --around "écart" --occurrence 0 --pad 160 --json

# Capturer en PNG uniquement la fenêtre ciblée ou un rognage chirurgical autour d'un texte
roadie agent capture --window 42 --around "écart" --box 500x300 --out /tmp/crop.png --json
roadie agent capture --window 42 --around "écart" --occurrence 1 --pad-x 240 --pad-y 120 --out /tmp/crop.png --json
roadie agent capture --window 42 --around "écart" --occurrence union --pad 40 --out /tmp/all-in-one.png --json
roadie agent capture --window 42 --around "écart" --occurrence all --box 400x200 --out /tmp/match.png --json
roadie agent capture --window 42 --rect 0,0,600,400 --out /tmp/zone.png --json

# Attendre l'apparition (ou la disparition avec --absent) d'un texte sans boucle côté agent
roadie agent wait --window 42 --text "Export terminé" --timeout 15 --interval 0.25 --json
roadie agent wait --window 42 --text "Chargement" --absent --timeout 15 --json
```

Notes :

- **Occurrences multiples** : `agent find` renvoie toutes les occurrences triées de haut en bas puis de gauche à droite (`index: 0, 1, 2…`). Par défaut, `agent capture --around` rogne autour de `--occurrence 0` tout en renvoyant `matchCount`, `selectedOccurrence` et `otherMatches` dans le JSON pour que l'agent sache immédiatement qu'il existe d'autres occurrences ; `--occurrence N`, `--occurrence union` et `--occurrence all` permettent ensuite de cibler précisément une occurrence, la boîte englobante ou une image par occurrence (`<base>-0.png`, `<base>-1.png`…).
- **Taille de la zone** : l'agent contrôle librement la taille via `--pad PX` (défaut `160`), `--pad-x PX --pad-y PX`, `--box WxH` (taille exacte centrée) ou `--rect X,Y,W,H` (coordonnées relatives au coin haut-gauche de la fenêtre).
- **Stages inactives** : `visibility` indique `active`, `inactive_stage` ou `offscreen`. Sur les applications Chromium/Electron en stage inactive, `freshnessWarning` signale que le rendu GPU peut être figé tant que la fenêtre n'est pas réaffichée.

## Ecrans, desktops et stages

```bash
roadie display list
roadie display current
roadie display focus 2

roadie desktop list
roadie desktop current
roadie desktop focus 2
roadie desktop prev
roadie desktop next
roadie desktop back-and-forth
roadie desktop summon 3
roadie desktop label 2 DeepWork
roadie desktop move 2 1

roadie stage list
roadie stage create 4
roadie stage rename 4 Comms
roadie stage switch 2
roadie stage assign 2 [--window ID] [--display N|UUID|NOM] [--stage-position N] [--follow|--no-follow]
roadie stage switch-position 2
roadie stage assign-position 2 [--window ID] [--display N|UUID|NOM] [--follow|--no-follow]
roadie stage switch-visible next
roadie stage switch-visible prev
roadie stage assign-empty
roadie stage summon WINDOW_ID
roadie stage move-to-display 2
roadie stage move-to-display right
roadie stage move-to-display right --no-follow
roadie stage prev
roadie stage next
```

`stage switch` et `stage assign` ciblent les IDs stables. `stage switch-position`
et `stage assign-position` ciblent l'ordre visible du navrail : la position 1 est
la premiere stage visible, meme si son ID interne est different.
`stage switch-visible prev|next` parcourt uniquement les stages non vides, dans
l'ordre affiche par le navrail. `stage assign-empty` envoie la fenetre active
vers la prochaine stage vide non nommee, ou en cree une si necessaire.

`desktop move N POSITION` place le bureau N de l'écran actif à la place POSITION
et renumérote les bureaux, comme le glisser de la vue d'ensemble ; ses stages,
fenêtres, nom et épinglages le suivent. `stage rename` refuse un nom déjà porté par
une autre stage : un nom de stage est unique dans tout Roadie.

`stage move-to-display` accepte un index d'ecran ou une direction
`left|right|up|down`. Sans flag, Roadie utilise la preference TOML :

```toml
[focus]
stage_move_follows_focus = false
```

`--follow` et `--no-follow` forcent ponctuellement le comportement. Le navrail
propose aussi cette action par clic droit sur une carte de stage, en listant les
autres ecrans disponibles.

## Rules

```bash
roadie rules validate --config ~/.config/roadies/roadies.toml
roadie rules list --json
roadie rules explain --app Terminal --title roadie --role AXWindow --stage dev --json
roadie rules add-once --app "Google Chrome" --display 1 --stage-position 1 --no-follow --ttl 30
roadie rules list-once --json
roadie rules clear-once [RULE_ID]
```

`rules add-once` ajoute une règle ponctuelle **en mémoire** (consommation unique + TTL de 1 à 600 s, défaut 30 s, sans écriture dans `roadies.toml`). La première fenêtre correspondante (`--app`, `--bundle-id`, `--title-prefix`, `--pid`) est placée dès sa création vers `--display`, `--desktop`, `--stage` ou `--stage-position`, sans suivre le focus par défaut (`--no-follow`). `--bundle-id` résout aussi les binaires lancés directement (ex. Chrome/Playwright via `proc_pidpath` → `.app/Info.plist`), et `--no-follow` capture puis restitue la fenêtre et l'écran actifs avant lancement (`returnFocusWindowID` / `returnDisplayID`). Idéal pour lancer des tests visuels dans une stage inactive sans clignotement ni vol de focus.

## Groupes de fenetres

```bash
roadie group create terminals 12345 67890
roadie group add terminals 11111
roadie group focus terminals 67890
roadie group remove terminals 12345
roadie group dissolve terminals
roadie group list
```

## Evenements et queries

```bash
roadie events tail 50
roadie events subscribe --from-now --initial-state
roadie events subscribe --from-now --type window.focused --scope window

roadie query state
roadie query windows
roadie query displays
roadie query desktops
roadie query stages
roadie query groups
roadie query rules
roadie query health
roadie query events
roadie query event_catalog
roadie query performance
roadie query restore
roadie query targets
```

Chaque `query` retourne un JSON stable (`query state` et `query stages` exposent notamment `position` — rang `1..N` dans le rail — et `isActive` par écran/desktop sur chaque stage) :

```json
{
  "kind": "windows",
  "data": []
}
```

## Mode Cibles

```bash
roadie targets list
roadie targets list --json
roadie targets list --source roadie|app|all
roadie targets list --filter TEXT --max 40
roadie targets pick QUERY_OR_LABEL
roadie targets pick QUERY_OR_LABEL --action focus|switch|send-active|click|double-click|right-click
roadie targets inspect TARGET_ID_OR_LABEL
roadie targets inspect TARGET_ID_OR_LABEL --json
roadie targets activate TARGET_ID_OR_LABEL --action focus
roadie targets activate TARGET_ID_OR_LABEL --action switch
roadie targets activate TARGET_ID_OR_LABEL --action send-active
roadie targets activate TARGET_ID_OR_LABEL --action click
roadie targets activate TARGET_ID_OR_LABEL --action double-click
roadie targets activate TARGET_ID_OR_LABEL --action right-click
roadie targets activate TARGET_ID_OR_LABEL --action command-click
roadie targets search
roadie targets actions
roadie undo
roadie launch --open-items --tabs
roadie project save Perso [--url URL] [--app BUNDLE_ID] [--note TEXTE]
roadie project info Perso [--json]
roadie project open Perso
roadie project list --json
roadie project delete Perso
roadie scratchpad assign [NOM] [--window ID]
roadie scratchpad toggle [NOM]
roadie scratchpad show [NOM]
roadie scratchpad hide [NOM]
roadie scratchpad release [NOM]
roadie scratchpad list [--json]
roadie clipboard list [--json]
roadie clipboard search REQUETE
roadie clipboard copy ID
roadie clipboard pin ID
roadie clipboard delete ID
roadie clipboard clear [--all]
roadie snippet list [--json]
roadie snippet expand MOT_CLE [--copy]
roadie timer start 15m [LIBELLE]
roadie timer pomodoro [LIBELLE]
roadie timer status
roadie timer cancel [ID]
roadie launch ~/Documents/rapport.pdf --stage Perso
roadie launch /Applications/Firefox.app --new-stage
roadie launch /System/Library/CoreServices/Finder.app --here --mouse
roadie targets show --json --labels-only
roadie targets hide
```

`--source app` et `--source all` lisent les zones applicatives uniquement si
`[experimental.app_targets].enabled = true`, ou si la commande ajoute
`--include-app-targets`. Les clics applicatifs restent coupes par defaut :
`click`, `double-click` et `right-click` exigent aussi
`[experimental.target_mode].app_mouse_actions_enabled = true`. Les actions
impossibles renvoient une erreur structuree au lieu de tenter un fallback
implicite.

La section `[experimental.target_mode]` permet aussi de couper tout le Mode
Cibles (`enabled = false`) ou seulement le picker (`picker_enabled = false`).

`targets search` ouvre le mode recherche (barre de saisie, toutes les fenetres
visibles), comme le raccourci configurable `search_hotkey`. `targets actions` l'ouvre
directement sur les verbes de la fenêtre active, comme `actions_hotkey`. `launch CHEMIN`
ouvre un fichier, un dossier ou une application comme Retour dans la barre, ou dans une
stage avec `--stage NOM`, `--here` (stage active) ou `--new-stage`, puis à une place avec
`--position left|right|full|float` ; `--preview-only`
montre 2 s l'aperçu actif sans rien ouvrir (diagnostic). Voir
`docs/fr/features.md`, section Mode recherche.

Dans cette barre, un `/` en premier caractère ouvre le mode commande. Ses
commandes (`/move`, `/stage`, `/screen`, `/bm`, `/grid`, `/doctor`, `/set`,
`/settings`...) appellent les mêmes services que les commandes `roadie`
ci-dessus, sans passer par le socket. Elles exigent que le daemon tourne. Voir
`docs/fr/features.md`, section Mode commande (`/`) et fenêtre de réglages.

`targets pick` applique l'action seulement si la requete pointe vers une cible
unique. En cas d'ambiguite, la commande affiche les candidates et ne change pas
le layout.

## Grille Ecran, Grille Fenetre Et Macros

```bash
roadie grid show --json
roadie grid show A --visual --duration 2
roadie grid interactive --scope display --duration 10
roadie grid interactive --scope focused_window --duration 10
roadie grid click A
roadie grid double-click A
roadie grid right-click A
roadie grid move A
roadie grid scroll-up A
roadie grid scroll-down A
roadie grid drag A L

roadie record start demo --duration 10
roadie record list
roadie record inspect demo --json
roadie record replay demo
roadie record delete demo
```

Les deux grilles sont configurees par `[experimental.target_grid]`.
`--scope display` correspond a la **Grille Ecran** et utilise l'ecran cible
complet. `--scope focused_window` correspond a la **Grille Fenetre** et utilise
la fenetre focussee comme racine, avec la meme recursion. Par defaut, les
labels suivent un pavé 3x3 naturel sur clavier Mac AZERTY français :
`A Z E / Q S D / W X C`, soit `hint_characters = "azeqsdwxc"`. Le mode
`interactive` zoome recursivement dans la cellule tapee. `Espace` clique la
zone courante, les fleches deplacent la selection au meme niveau, `Backspace`
remonte, `R` revient a la grille racine et `Esc` annule. Au niveau racine, les
fleches changent l'ecran cible dans la direction demandee. Le comportement au
bord de la grille est configure par `arrow_edge_behavior = "clamp"` ou `"wrap"`.
`wake_mouse_pixels` provoque un micro aller-retour du curseur a chaque changement
de grille pour reveiller les controles hover; `0` le desactive. Si
`mouse_follow_grid = true`, le curseur suit plutot le centre de la cellule
courante, utile pour reveiller les controles d'une video sur un autre ecran.
Si `focus_follow_grid = true`, la fenetre sous la cellule courante prend aussi
le focus.
`label_placement = "callout"` garde les bulles externes; `"center"` place les
labels au milieu des cellules. `overlay_label_background_opacity` regle
l'opacite du fond des labels de grille, de `0.0` transparent a `1.0` opaque.
Le timeout interactif est rearme a chaque mouvement de grille.
Les macros sont configurees par
`[experimental.target_record]`. Les recordings conservent les coordonnees, la
meilleure cible Roadie/AX si disponible, et un chemin de grille de secours. Le
texte saisi n'est pas enregistre par defaut. L'indicateur d'enregistrement se
regle avec `indicator = "notification"`, `"navrail"`, `"both"` ou `"none"`.
Quand il est affiche dans le navrail, `navrail_bottom_offset` controle sa
distance au bas du rail en pixels.

## Raccourcis

Le sélecteur accepte aussi des commandes pour un geste ou un outil externe :

```sh
roadie switcher show --profile all
roadie switcher next
roadie switcher previous
roadie switcher accept
roadie switcher cancel
```

`show` sans profil choisit le premier profil configuré. `--json` renvoie le statut
de mise en file. Le composant graphique exécute ensuite la commande. Voir le
[guide du sélecteur](window-switcher.md) pour les profils et leurs filtres.

Roadie intègre le raccourci de recherche `search_hotkey` (voir `[experimental.target_mode]`), les profils du [sélecteur de fenêtres](window-switcher.md) **et ses propres raccourcis globaux autonomes** (`[[shortcuts]]`, sans BetterTouchTool ni Karabiner) :

```sh
roadie config init --preset standard          # crée config.toml avec raccourcis autonomes si absent
roadie shortcuts presets                      # liste standard, vim, minimal
roadie shortcuts apply-preset standard        # fusionne sans écraser l'existant (--replace pour remplacer)
roadie shortcuts list [--json]                # liste les raccourcis configurés
roadie shortcuts add "alt+g" "window gather-app"
roadie shortcuts remove "alt+g"
roadie shortcuts check [--json]               # vérifie validité et collisions
```

## Accueil, profils d’écrans et export portable

```bash
# Bilan de démarrage (permissions réelles du démon, config, raccourcis)
roadie onboarding [--json]

# Profils matériels d'écrans (topologie indépendante des UUID, garde anti-écrasement 60 s)
roadie profile list [--json]
roadie profile save <nom>
roadie profile match [--json]
roadie profile delete <nom>

# Export / import JSON portable (TOML chemins ~, projets, profils ; jamais de secrets/presse-papiers)
roadie config export [FICHIER]
roadie config import <FICHIER> [--dry-run] [--force]
```

Si tu préfères un outil externe pour les autres commandes, le dossier `examples/` contient aussi des fichiers prêts à l'emploi :

- `examples/skhd/skhdrc` : raccourcis pour [skhd](https://github.com/koekeishiya/skhd). Copie-le vers `~/.config/skhd/skhdrc`, puis lance `skhd --reload`.
- `examples/karabiner/roadie.json` : règles pour Karabiner-Elements. Copie-le vers `~/.config/karabiner/assets/complex_modifications/`, puis active les règles dans Karabiner-Elements > Complex Modifications > Add predefined rule.

Les deux fichiers appellent `~/.local/bin/roadie`. Ils couvrent le focus, le déplacement de fenêtre, le changement de stage et de desktop, le mode de layout et le rééquilibrage. Avec BetterTouchTool, crée un déclencheur de type « Execute Terminal Command » avec les mêmes commandes.

Comme le daemon exécute les commandes, ces outils n'ont pas besoin de la permission Accessibilité pour `roadie` (voir [Permissions](../../README.fr.md#permissions)).

`launch CHEMIN --here --mouse` ramène la fenêtre existante dans la stage active du bureau affiché sous la souris, ou ouvre l’application dans cette destination. Le focus clavier peut rester sur un autre écran. `--mouse` exige `--here`.
