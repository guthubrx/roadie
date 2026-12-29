# Journal des sessions Roadie

Historique des livraisons, une entrée par session, de la plus ancienne à la plus récente.
Ce fichier a été sorti d'`AGENTS.md` par la session 155. Ajoute chaque nouveau bilan à la fin.

Session 029 implémentée le 2026-10-14 : fermeture confirmée propagée au StageStore,
grâce transitoire de 15 secondes conservée, cible p95 inférieure à 400 ms.
Tests ciblés : 117 succès. Suite complète : 1466 succès. Revue finale approuvée.
Audit v14 : A, aucun finding, validateur conforme. Build Release installé et signé.
Runtime Roadie actif sur le PID 93111. Une fermeture réelle a produit le marqueur
`confirmedClosedAt` et un rafraîchissement du rail 90 ms après la détection.
Source 94e15e7cc6d5b682329a5efb9fe697f1ed938db9 intégrée par
4b1f4171564997355c99f09bf659b405cf12c09e et poussée sur origin/main.
Artefacts : specs/029-navrail-fermeture/. Reçu :
specs/029-navrail-fermeture/validation/livraison029.md.
Session 030 implémentée et installée : récupération des fenêtres sur écran absent au démarrage.
1471 tests isolés et 1527 tests combinés réussis. Redémarrage vérifié, quatre contrôles santé OK.
Session 031 implémentée et installée : numéro et nom temporaires ; Alt gauche grille, Alt droite libellés.
1 540 tests combinés réussis, captures avant/après et expiration vérifiées, santé OK.
Les repères des stages vides suivent aussi la visibilité temporaire des noms.
Session 032 implémentée et installée : avant des vignettes aligné, hauteur des emplacements réglable,
repère de dépôt et géométrie stable pendant le glisser. Hauteur installée 120 points, gap 13 conservé.
1477 tests isolés et 1544 tests combinés réussis. Deux rails vérifiés, dix scopes conservés.
Session 033 implémentée et installée : légendes compactes sous les aperçus, perspective optionnelle.
14 points, écart 4, emplacement 112 points ; visibilité temporaire et raccourcis conservés.
Dépôt Outlook corrigé : deux gestes complets et six cycles de maintien rejoués en test isolé.
Échec sans correctif, succès avec correctif. 1550 tests combinés réussis en mode séquentiel.
Sources de production installées inchangées, UUID vérifié. PID 34131, quatre contrôles santé OK.
Session 034 implémentée et installée : une fenêtre encore illisible sur un autre écran
ne fait plus réduire les voisines. Reprise automatique dès lecture AX valide, budget conservé.
1484 tests isolés et 1551 tests combinés réussis. Contrôle réel avec disponibilité retardée
3 secondes : voisines stables, placement sans échec, cadres restaurés après fermeture.
UUID 2B510D42-C812-384F-952E-59E17AA95A6C, PID 15020, quatre contrôles santé OK.
Session 036 implémentée et installée : présence CG ID/PID distincte du placement,
conservation des groupes et du rail pendant le plein écran natif. 1490 tests isolés et
1557 combinés réussis. Reproduction réelle avant/après à 22 s ; huit affectations conservées.
Outlook récupéré dans une stage séparée après perte antérieure à l’installation.
PID 53642, signature stable, quatre contrôles santé OK ; diaporama de preuves vérifié.
Session 037 implémentée et installée : inventaire transmis au tiler, attente AX sur
le même écran, observations par lot, feuilles XPC exclues et glisser partagé verrouillé.
Sept mécanismes corrigés de 035 intégrés. 1587 tests dans 183 suites réussis ;
278 empreintes Sources/Tests inchangées. UUID 795C9759-EE86-3D9C-B720-0BCB7430213F.
PID 62842, signature stable, quatre contrôles santé OK. Dépôts natifs et plein écran
35 s vérifiés sur l'écran interne. Stage 4 restaurée, tests temporaires retirés.
Limites et preuves : specs/037-fiabilite-placement/validation/livraison037.md.
Session 038 implémentée et installée : champ de saisie AppKit, édition macOS,
sélection des suggestions par Haut/Bas et clic, validation du choix par Retour.
127 tests ciblés et 1597 tests / 185 suites réussis. Parcours natifs vérifiés.
PID 96284, signature stable, quatre contrôles santé OK ; T3 conservé.
Preuves et limites : specs/038-saisie-native/validation/livraison038.md.
Session 040 implémentée et installée : watcher du statut d'enregistrement filtré,
rappel poursuivi sur les autres membres, fenêtres réduites restaurées avant focus,
arrêt AX après délai dépassé et échecs de masquage détaillés.
1 612 tests / 188 suites et 26 tests de scripts réussis. Revue traitée.
UUID EAC639A1-B54B-339F-98AD-950C4D5F0F3E, PID 46802, quatre contrôles santé OK.
Preuves visuelles indisponibles ; limites : specs/040-reactivite-rappel/validation/validation.md.
Session 041 implémentée et installée : aperçu translucide du réordonnancement à la
future place des cartes, trait bleu retiré, destinations fixes et aimantation réglable
0–100 % dans Paramètres > Rail (défaut 50). 1 616 tests / 189 suites réussis,
puis 22 tests ciblés après revue ; deux revues traitées. UUID
3533388F-83B1-3F5A-995C-B525D7656291, PID 83654, quatre contrôles santé OK.
Preuves visuelles incomplètes : bureau inaccessible. Validation :
specs/041-apercu-reordonnancement/validation/validation.md.
Session 042 implémentée et installée : acquisitions des lecteurs hors fil principal,
cache du rail par écran, lectures AX de secours mutualisées, mutations BSP linéaires,
textes de recherche préparés et copies de réordonnancement réutilisées.
Générations des caches AX vérifiées après revue. 1 628 tests / 192 suites réussis,
sans benchmark. UUID 7C7282EB-E1CB-3F6A-8AE6-0974BEA2DAF5, PID 8095,
signature conservée et quatre contrôles santé OK. Deuxième passage de revue
indisponible (transport Bridget) ; limites dans specs/042-couts-traitement/validation/validation.md.
Session 043 implémentée et installée : poignées des séparations spatialBsp réglables
dans Tuilage, historique AX borné et priorité des gestes récents face aux refus de taille.
1 685 tests / 199 suites et 26 tests de scripts réussis ; deuxième revue T3 favorable.
UUID C17A941A-2EAE-3084-BA67-E379185E9EA9, PID 89776, quatre contrôles santé OK.
Signature et configuration conservées. Preuves incomplètes : bureau inaccessible ;
gestes natifs à vérifier. Détail : specs/043-redimensionnement-fiable/validation/validation.md.
Trois sous-agents T3 avec fichiers exclusifs ; intégration et validation par le parent.
Session 044 implémentée et installée : fenêtres décoratives JankyBorders exclues du
masquage des poignées ; repère contrasté 4 × 32 points, réglage existant conservé.
1 689 tests / 199 suites réussis, comparaison logicielle à deux/quatre fenêtres et
revue indépendante favorable bornée. Aucun gain de latence réelle revendiqué.
UUID DEA0CA0C-6175-35D6-8A08-68473D919EC1, PID 54197, quatre contrôles santé OK.
macOS confirme un panneau de poignée pour les deux fenêtres de l'écran externe.
Signature/configuration conservées. Geste réel et capture non vérifiés : bureau
inaccessible. Reçu : specs/044-poignees-visibles/validation/validation.md.
Session 045 implémentée et installée : capture des bords conservée malgré la zone géométrique
des poignées et les décorations ; seule une poignée acceptée reprend le geste.
1 693 tests / 199 suites réussis ; revue traitée et enchaînement natif/poignée vérifié.
UUID 60B2AD40-0F27-3EB6-BA6D-08570FEF5290, PID 65772, quatre contrôles santé OK.
Configuration et certificat conservés. Parcours réel assisté : gestes reconnus et taille
conservée, confirmation utilisateur. Preuves visuelles incomplètes : bureau inaccessible.
Reçu : specs/045-capture-redimensionnement/validation.md.
Session 046 implémentée et installée : écran actif par défaut pour les nouvelles
fenêtres, choix français et aide dans Tuilage, choix explicites conservés et repli
sur l'écran de la fenêtre si aucun écran actif n'est connu. Docs FR/EN alignées.
1 696 tests / 199 suites réussis, revue traitée. UUID
90FAA3EE-A562-3103-8953-A520E2A0AE62, PID 83745, quatre contrôles santé OK.
Complément d'aide : effet possible sur la réactivité expliqué, sans gain garanti.
Configuration et certificat conservés. Preuves visuelles incomplètes : bureau
inaccessible. Reçu : specs/046-placement-ecran-actif/validation.md.
Session 047 implémentée et installée : `roadie toggle floating` fait flotter la fenêtre
active dans sa stage, puis la remet au tuilage (épinglage de portée stage, lisible par
les versions antérieures). Menu « Fenêtre » aligné, commande routée vers le daemon.
1 707 tests / 200 suites réussis ; revue traitée. UUID 7DE5FFC6-67B3-3CD2-A7B3-3C4CB9A1694E,
PID 64518, quatre contrôles santé OK. Aller-retour réel vérifié sur Firefox.
Reçu : specs/047-fenetre-flottante/validation.md.
Sessions 048, 051, 049 et 050 implémentées et installées (pipeline du 18 octobre) :
consommation au repos 11,45 % → 2,34 % d'un cœur (ADR 015), constats HIGH de l'audit
performance corrigés sauf D-02 (décision utilisateur), santé `macos-window-settings`,
double-clic de barre de titre désactivé par défaut. 1 744 tests / 208 suites.
Audits V15 inconclusive : historique Git analysé seulement depuis v0.4.0 (option A,
sans fuite), adaptateur V15 sans arguments. UUID 7FAEFA94-B08E-3C14-B9B4-852B532C97E3.
Reçus : specs/048-consommation-repos/, 051-constats-high/, 049-reglages-macos/, 050-double-clic-titre/.
Session 052 implémentée et installée : nettoyage autorisé des douze stages vides,
stages occupées prioritaires, rail défilable et fantôme aligné avec les destinations.
Parking réutilisant les emplacements vides compatibles ; homonymes ambigus préservés.
A-11 : ancrage mémorisé au clic, acquisition au premier glisser avec cible gérée.
Revue traitée : réordonnancement par groupe, case vide active protégée, ancrage
invalidé abandonné et hauteur de défilement limitée à la zone utilisable.
1 754 tests / 209 suites réussis. UUID DFB9822B-301D-38BE-85FB-5586254D4370,
PID 25248, cinq contrôles santé OK. Quatre stages occupées et dix membres conservés.
V15 : historique borné explicite, 63 tests courants/39 isolés, commit 744f30b dans
00.Generic. Preuves visuelles incomplètes : bureau inaccessible. Reçu :
specs/052-rail-reconnexions/validation.md.
Session 053 implémentée et installée : ordre choisi conservé, création d'une stage
en haut, entre deux cartes ou en bas à l'emplacement du dépôt. Ancre stable résolue
dans la transaction, cartes figées pendant le geste, conflits refusés sans mutation.
Repère « Nouvelle stage », aucun repli sur le rail source. 1 758 tests / 210 suites,
revue indépendante traitée. UUID 458CF5AB-3B7E-3F5A-9B09-656E7B0FF331, PID 81466,
cinq contrôles santé OK. Configuration/certificat conservés. Bureau inaccessible ;
essai utilisateur proposé. Reçu : specs/053-depot-rail/validation.md.
Complément 053 installé après essai utilisateur : stage nommée vide identifiable
avec contour/nom/numéro et « Vide » permanents ; stages anonymes vides masquées.
1 760 tests / 210 suites réussis, revue traitée. UUID
DAF8ED16-F7D6-30AE-A800-A338ACEF5027, PID 27951, cinq contrôles santé OK.
Configuration et signature conservées ; nouveau rendu réel non capturé, CUA inaccessible.
Session 054 : version mineure 0.6.0 publiée avec README, notes FR/EN et changelog
regroupé. 1 760 tests / 210 suites et 26 scripts réussis ; revue traitée. DMG arm64
vérifié et signé ad hoc. Installation locale 0.6.0, PID 95762, santé 5/5 ; certificat
et configuration conservés. UUID F48FF668-E529-395C-ADD8-DA3D0CD1E2F0.
Release https://github.com/guthubrx/roadie/releases/tag/v0.6.0 (Latest), DMG/SHA-256
retéléchargés et identiques. Tag d78fe561 ; branche supprimée, builds/temporaires
nettoyés, worktree de conversation actif conservé détaché.
Reçu : specs/054-release-060/validation.md.
Session 055 installée : toggle fullscreen masque le rail, même au survol, sans
plein écran natif. Une fenêtre déjà grande entre aussi dans le mode explicite.
Ctrl gauche + Alt gauche + F configuré dans BTT et relu ; pin conservé.
1 761 tests / 211 suites réussis, revue traitée ; UUID
E2CE37E8-CD10-3D53-978A-95F10F997E47, PID17507, cinq contrôles santé OK.
Docs FR/EN et changelog Non publié à jour. CUA inaccessible, essai utilisateur
proposé. Code b92dc331 intégré/poussé, branche et build nettoyés.
Reçu : specs/055-fullscreen-sans-rail/validation.md.
Session 056 installée : sélecteur de fenêtres intégré aux bureaux/stages/écrans,
recherche, profils, styles et grille à côté du grand aperçu. Raccourcis internes
facultatifs ; Cmd+Tab et Cmd+Maj+Tab configurés dans BTT par commandes CLI.
1 849 tests / 222 suites, puis 88 tests ciblés après le dernier ajustement ;
28 tests de scripts réussis. Trois revues traitées. UUID
E71B3887-DD49-3060-87CA-162E9307A4F5, PID 8089, santé 5/5.
Configuration et certificat conservés. Parcours initial confirmé par l'utilisateur,
capture finale vérifiée ; Cmd+Tab externe et validation au relâchement confirmés
après correction BTT. Preuve complète des interactions non enregistrée.
Reçu : specs/056-selecteur-fenetres/validation.md.
Session 057 installée : paramètres regroupés par usage, profils dédiés et capture
native des raccourcis. Gestionnaire Roadie/BTT/externe, trois modes au relâchement,
recherche/actions contextuelles et apparence par profil. Flèches acceptées avec
les modificateurs maintenus, survol sélectionne et clic active.
1 869 tests / 227 suites et 28 scripts réussis ; revue indépendante traitée.
UUID 20584940-BB44-3A34-8DE1-EFC0D35D6159, PID 84023, santé 5/5.
Navigation réelle aux quatre flèches avec Commande maintenue après Cmd+Tab
confirmée par l'utilisateur le 23 octobre 2026.
Configuration et certificat conservés. Captures de la fenêtre installée vérifiées,
parcours complet de capture des touches et liaison BTT non enregistré.
Reçu : specs/057-parametres-raccourcis/validation.md.
Session 058 installée : formulaires compacts alignés dans les douze catégories,
règles repliables et aides défilables. Onglets du sélecteur sur toute la largeur,
segments égaux et sélection visible ; deux rangées à grande police.
Configuration/raccourcis conservés. 1 876 tests / 231 suites et 28 scripts réussis.
UUID final 7993A537-B6B2-3509-A069-FA1854E802C7, PID 11485, santé 5/5.
Deux revues traitées. Captures réelles initiales vérifiées ; dernier rendu des
onglets contrôlé en test natif, parcours complet des aides non enregistré.
Reçu : specs/058-coherence-parametres/validation.md.
Session 059 : 0.7.0 publiée, notes et documentation FR/EN à jour. Changelog
regroupé depuis 0.6.0 ; revue traitée. 1 876 tests / 231 suites et 28 scripts OK.
DMG arm64 et SHA-256 vérifiés après téléchargement GitHub. Tag 808ba047,
release Latest : https://github.com/guthubrx/roadie/releases/tag/v0.7.0.
Installation locale 0.7.0, UUID 35F47682-FF59-3D44-86B2-6345129B5B81,
PID 60119, santé 5/5 ; certificat et configuration conservés. Branche supprimée,
builds et temporaires nettoyés ; worktree actif conservé détaché.
Reçu : specs/059-release-070/validation.md.
Session 060 installée : cinq organisations du sélecteur, choix commun et par profil,
sans nouveau raccourci ni changement d'affectation. Fidélité des cartes et du détail
corrigée ; taille automatique cherchant une page et colonnes de bureaux si besoin.
1 900 tests / 235 suites et 28 scripts réussis. UUID
E367325B-3C1D-3958-B982-886E7E2BD915, PID 21019, santé 5/5.
Certificat et configuration conservés à la dernière installation. Onze fenêtres,
quatre bureaux et sept stages sans défilement : tests natifs 120/220/400 points,
écrans 1920×1080 et 3840×2160. Ouverture installée capturée en grille classique ;
parcours complet des paramètres et capture finale par sections non enregistrés.
Revue indépendante non démarrée : admission Bridget auto_admission_invalid.
Reçu : specs/060-presentations-selecteur/validation.md.
Session 061 : vue globale Archipel/Baies avec loupe de fenêtre au survol, grossissement
100–250%, CLI overview et raccourci interne facultatif. Geste BTT trois doigts haut
confirmé ; conflit Mission Control natif désactivé après sauvegarde et relecture.
Port graphique fidèle à la référence, bandeau épuré sans logo/compteurs ni pied.
Overlay couvrant NSScreen.frame, sans Space dédié, fermeture Échap vérifiée.
1918 tests /238 suites et28 scripts réussis. UUID DFD88CB9-B19B-3164-94C7-31CF4550EBDC,
PID46329, santé5/5 ; certificat et choix utilisateur160% conservés. Preuves natives
actualisées ; clics finaux, menu ouvert et geste après correction partiellement vérifiés.
Revue de code distante indisponible, sans verdict favorable inventé.
Reçu : specs/061-vue-ensemble/validation.md ; clôture Git/audit dans les notes de l’audit final.
Session 062 installée : fenêtres des stages masquées rétrécies par Mission Control. Pause de la
disposition et relevés provisoires pendant Mission Control, masquage en position seule, écriture
sans réponse (−25204) reprise au lieu d'être acceptée. ADR 019. 1 928 tests / 240 suites ;
Mission Control réel sans changement de taille. PID 94362, santé 5/5.
Reçu : specs/062-fenetres-mission-control/validation.md.
Session 063 : 0.8.0 publiée (Latest), tag 7b64afe2, DMG/SHA-256 retéléchargés identiques ;
installation locale 0.8.0, UUID F5122397-3E44-3F71-8172-5D668E435652, santé 5/5. Branches,
worktree d'audit et builds nettoyés. Revue indépendante non admise (Bridget permissions_changed).
Reçu : specs/063-release-080/validation.md. Session 064 abandonnée : film et captures retirés (contenus privés lisibles),
commit remplacé sur main ; README et guides inchangés depuis 0.8.0.
Session 065 installée : fenêtres fermées mais gardées en mémoire par leur application
(AlDente) écartées du sélecteur et de la vue d'ensemble : non listées par AX, application
visible, aucun bureau SkyLight. 1 934 tests / 241 suites. PID 62987, santé 5/5.
Contrôle réel sans AlDente ; diaporama non produit (contenu privé). Reçu :
specs/065-fenetres-conservees/validation.md.
Sessions 066, 067, 068 et 070 installées puis publiées en 0.9.0 (session 069) : bureaux
réordonnés et déplacés entre écrans, stages et fenêtres glissées dans la vue d'ensemble,
noms de stage uniques (doublons nettoyés, écran branché prioritaire), refus de taille
durable contre l'oscillation des fenêtres à format imposé. 1 954 tests / 248 suites.
Reçus : specs/066-reordonner-bureaux/, 067-deplacer-stages/, 068-tailles-imposees/,
070-glisser-entre-ecrans/, 069-release-090/validation.md.
Session 071 publiée en 0.10.0 (session 072) : aperçu en direct des déplacements avec
fantômes, création d'une stage ou d'un bureau en déposant dans le vide, centrage vertical,
visée sur la disposition affichée, contour bleu unique de la stage qui reçoit une fenêtre.
Complément 068 : refus de taille conservé quand l'application revient d'elle-même.
Reçus : specs/071-apercu-direct/, 072-release-0100/validation.md.
Sessions 073 et 074 installées : lanceur dans la barre Capslock+F (applications, fenêtres,
stages, bureaux, cibles), classement appris, verbes et destinations par Tab, liste à la
manière d'Alfred. 1 976 tests, santé 5/5. Référence : docs/analyses/2026-10-25-reference-alfred.html.
Session 075 installée : variantes ⌘/⌥/⌃ + Retour annoncées sur la ligne, ⌘1 à ⌘9, → pour
les verbes, Capslock + Maj + F et `roadie targets actions`, flotter ou tuiler cette fenêtre ou
toujours l'application (règle `affinity-app-…` unique). 1 983 tests, santé 5/5.
Session 076 installée : classement du lanceur selon la stage active, vignettes réelles des
fenêtres avec pastille. 1 989 tests, santé 5/5.
Session 077 installée : fichiers dans le lanceur (Spotlight), fichier déjà ouvert → sa fenêtre,
stage du dossier, Finder, Quick Look, ⌘C, `roadie launch`. 1 997 tests, santé 5/5.
Session 078 installée : aperçu actif du lanceur (vraies fenêtres déplacées, fantôme, Échap
restaure, disposition suspendue au plus 1,5 s sans renouvellement). 2 001 tests, santé 5/5.
Session 083 installée : fenêtre neuve gardée sur l'écran actif (rattachement physique après
5 s seulement), refus de taille répété durable (T3 Code), écriture annulée deux fois retenue
(émulateur), fenêtres retirées par leur application marquées fermées (AlDente 781).
2 006 tests / 269 suites, santé 5/5. Reçu : specs/083-stabilite-placement/validation.md.
Session 079 installée : phrase complète FR/EN (`fire perso gauche`), ⌘S garde une action
(abréviation, commande `roadie launch … --position …`). 2 008 tests, santé 5/5.
Session 080 installée : projets de stage (enregistrer, rouvrir aux mêmes cadres, même après
redémarrage), `roadie project save|open|list|delete`. 2 017 tests, santé 5/5.
Session 081 installée : barre vide utile, `roadie undo`, règles proposées avec chip. Les
fichiers du lanceur suivent `TestEnvironment.launcherFile`. 2 024 tests, santé 5/5.
Session 082 installée : documents et onglets ouverts dans la recherche (Firefox non couvert),
diagnostic `roadie launch --open-items`. 2 028 tests, santé 5/5.
Session 086 installée : échec d'écriture identique répété gardé durable (boucle T3 Code à 31 s
en `bsp`), applications lentes nommées dans `live_tick.axSlowApps` pour les passes d'au moins 1 s.
2 037 tests / 280 suites, santé 5/5. Reçu : specs/086-echecs-durables/validation.md.
Session 096 installée : « Souvent ici » et « Recherches récentes » de la barre vide réglables
(`idle_frequent_*`, `idle_recent_searches_*`, Paramètres > Recherche). 2 119 tests, santé 5/5.
Session 097 installée : « Revenir » saute la fenêtre en cours ; après Échap, la fenêtre et l'élément
qui avaient le clavier le retrouvent (AX). Essai réel dans T3 Code à confirmer (`launcher.focus_restore`).
2 121 tests, santé 5/5. Reçus : specs/096-barre-vide-reglages/, specs/097-focus-apres-barre/validation.md.
Sessions 100 à 105 installées : tilde et accents par touche morte gardés ; thèmes d'Alfred (thème sombre,
nombre de résultats) ; barre déplaçable, place retenue ; `> commande` dans le terminal choisi ; signets de
Firefox (profils, étiquettes, mots-clés, icônes), Safari, Chrome et onglets Firefox ; commandes système, ⌘L,
⌫ dossier, tri, `roadie launcher reset`. 2 158 tests / 305 suites, PID 33419, santé 5/5. Reçus : specs/100 à 105.
Session 106 installée : Cmd+Tab entre un plein écran natif et le bureau ordinaire, dans les deux sens
(ouverture LaunchServices puis élément AX par jeton distant, ADR 020) ; liste relue au lieu d'être vide.
Réglage macOS « passer à un espace avec des fenêtres ouvertes » requis. Aller-retour confirmé par l'utilisateur.
Reçu : specs/106-cmdtab-plein-ecran/validation.md.
Sessions 107 et 108 : recherche des paramètres qui filtre la colonne de gauche (index des valeurs, résultats
paresseux : « p » 4,6 s → 0,2 s) ; Paramètres > Raccourcis réunit toutes les touches réglées par appui, les
commandes `roadie` de BTT avec leur gestionnaire (BTT, Roadie `[[shortcuts]]`, personne) et les conflits.
⌘L était pris par BTT (`roadie focus right`) : `btt_pause_keys` met BTT en pause pendant la barre.
2 170 tests / 308 suites. Reçus : specs/107-recherche-parametres/, specs/108-raccourcis-reunis/.
Session 093 (audit V15 de la base de code, specs/093-audit-codebase/) et session 098 (focus clavier après
Échap) intégrées dans main le 28 octobre 2026 : 2 205 tests / 312 suites et 28 tests de scripts réussis.
Fusion préparée par Codex conservée sous l'étiquette `archive/093-fusion-preparee-20261027`. Le numéro 093
reste partagé avec specs/093-ordres-alfred.
Session 109 installée : clic droit sur une stage du rail > « Supprimer la stage », nommée ou non, si elle n'a plus
de fenêtre (stage active et écran absent exclus, raison affichée). 2 208 tests / 313 suites, PID 16562, santé 5/5.
Reçu : specs/109-supprimer-stage/validation.md.
Session 110 installée : Retour sur un calcul copie toujours et ouvre aussi Calculette si `calc_opens_calculator`
(Paramètres > Recherche, désactivé par défaut). 2 212 tests / 314 suites, PID 39168, santé 5/5.
Reçu : specs/110-calc-calculette/validation.md.
Sessions 111 à 120 installées (reprise d'Alfred terminée) : ordre appris des verbes, forme des tuiles, `in` et `tags`,
historique des navigateurs, réglages dans la barre et ⌘,, documents récents (macOS et Office), vues Texte, Image et PDF
des workflows, petites reprises (open, find, types, calcul, défilement, recherches web, Spotlight), boutons Remote et
cache des Script Filters. 2 252 tests / 324 suites, PID 18000, santé 5/5. Corpus : 92 workflows sur 102 complets.
Reçus : specs/111-ordre-verbes/ à specs/120-remote-cache/.
Session 121 installée : icône de l'application à gauche du titre dans le sélecteur (`switcher.app_icon`, activée
par défaut), taille automatique selon le texte ou 12 à 64 points (`switcher.app_icon_size`). 2 257 tests / 325 suites.
Reçu : specs/121-icone-selecteur/validation.md.
Session 122 installée : sélecteur réduit aux fenêtres (ni « Roadie », ni résumé, ni aide des touches ou du relâchement). 2 259 tests / 326 suites.
Reçu : specs/122-selecteur-epure/validation.md.
Session 123 installée : barre rapide sous charge (fil principal bloqué 1,2 s → 0,26 s au plus, historique 1 à 9 ms par
touche, fichiers ouverts en 50 ms et gardés devant ceux de Spotlight, ADR 021). 2 264 tests / 329 suites.
Reçu : specs/123-barre-rapide/validation.md.
Session 124 : README FR/EN, guides docs/*/launcher.md et About GitHub mis à jour ; captures sans donnée privée générées par
`ROADIE_DOC_SHOTS_DIR=… scripts/test --filter Spec124` dans docs/assets/screenshots/. Reçu : specs/124-doc-lanceur/validation.md.
Session 125 installée : fenêtres toujours flottantes par application et titre (`[[exclusions.floating_windows]]`, `#` nombre,
`*` texte, priorité 9 100), menu Fenêtre et Paramètres > Règles, `roadie window explain`, premier cadre. Rappels de
Thunderbird confirmés par l'utilisateur. 2 272 tests / 331 suites. Reçu : specs/125-fenetres-appoint/validation.md.
Session 126 installée : barre, sélecteur et vue d'ensemble en anglais ou en français selon macOS (`tr(fr, en)`,
`UILanguage`, `ROADIE_LANGUAGE`, français fixé par `scripts/test`), verbes et bureaux trouvés dans les deux langues.
Captures EN par défaut, FR dans `docs/assets/screenshots/fr/`. 2 276 tests / 332 suites. Reçu : specs/126-interface-anglaise/.
Session 127 installée : interface entièrement traduite (`tr(fr, en)`, ~1 300 textes), réglage `[interface] language`
(`auto` par défaut, `fr`, `en`, relance de Roadie). Poste de l'utilisateur en `en-US` : Roadie s'y affiche en anglais,
choix confirmé. 2 278 tests / 333 suites. Reçu : specs/127-traduction-complete/validation.md.
Session 128 : 0.11.0 publiée (sessions 073 à 127 : lanceur, workflows d'Alfred, interface EN/FR). Notes
docs/releases/v0.11.0*.md, reçu specs/128-release-0110/validation.md.
Audit V15 du 29 octobre 2026 (audits/2026-10-29/session-2026-10-29-codebase-01) : inconclusive, aucun défaut grave.
Session 129 installée : ses six constats corrigés (actions de workflow sans délai comme Alfred, commandes système
attendues 600 s avec notification d'échec, index des littéraux, parcours Firefox O(n)), code mort retiré.
2 272 tests / 332 suites, PID 79678, santé 5/5. Reçu : specs/129-corrections-audit/validation.md.
Session 130 : 0.11.1 publiée (corrections de l'audit). Notes docs/releases/v0.11.1*.md, reçu
specs/130-release-0111/validation.md.
Session 131 installée : actions d'Alfred dans la barre (verbes de fichiers, texte, onglets, applications ; Informations =
fenêtre ⌘I du Finder), ⌘/⌥/⌃ + Retour réglables, menus de l'application active, commandes système et Musique,
nouveautés d'Alfred 6 (grille `apps`, `symbols`, thèmes en verre, tableaux Markdown). Vue Texte sans champ de saisie
qui plantait Roadie corrigée. Audit V15 A/pass. Reçu : specs/131-actions-alfred/validation.md.
Session 132 installée : fenêtres flottantes décalées hors du rail à l'ouverture (`floating_avoid_rail`), place retenue
par règle (`remember_frame`, `~/.roadies/floating-frames.json`). Reçu : specs/132-place-fenetres-flottantes/.
Session 133 installée : recherche à l'écran séparée du lanceur (`screen_search_hotkey`, Capslock + F chez
l'utilisateur ; `roadie targets screen`). Session 134 installée : fautes de frappe rattrapées (`typo_max_errors`),
clic à l'écran fiable juste après la barre, Maj + étiquette qui clique sans Maj, `launcher_on_screen`.
`pick_modifier = control` chez l'utilisateur (Maj + chiffre tape en AZERTY). 2 335 tests / 347 suites.
Reçus : specs/133-recherche-ecran/, specs/134-fautes-de-frappe/validation.md.
Sessions 135 à 137 installées : zones récentes (endroits cliqués par la recherche à l'écran et par les clics, avec
photo) dans un profil du sélecteur `source = "zones"` (Option+Tab chez l'utilisateur), même comportement que Cmd+Tab,
retour et clic, aller-retour, bordure jaune sur l'application, photos reprises en quittant une fenêtre, 20 zones,
24 h, 3 zones de clics par fenêtre ; icônes des cartes (× et sens interdit). Reçus : specs/135 à 137.
Session 138 : 0.12.0 publiée (sessions 131 à 137). Reçu : specs/138-release-0120/validation.md.

Session 139 installée : Maj seule recule dans Cmd+Tab et Option+Tab (`SwitcherShiftTap`), images de zones réalistes.
Session 140 installée : zones de clics par application (`[[switcher.zone_clicks_per_app]]`, valeur globale sinon).
Session 141 : 0.13.0 publiée (Latest), tag 57fe791e. Reçu : specs/141-release-0130/validation.md.
Session 142 implémentée et installée : suivi des voisines pendant un redimensionnement natif
en spatialBsp, écriture asynchrone coalescée et proportions finales enregistrées une fois.
2 375 tests / 355 suites et 28 tests de scripts réussis ; première revue traitée,
seconde non admise par Bridget. UUID 4ED973A1-25AE-39EA-86B7-DA47F3FC7E6D,
PID 81878, santé 5/5 ; certificat et configuration conservés. Commit local,
sans release. Preuves partielles : Mac verrouillé avant l’essai après installation ;
aucun gain de latence native revendiqué. Reçu : specs/142-redimensionnement-natif/validation.md.

Session 143 installée : voisines réelles pendant le glisser, option immédiate live_drag_preview
dans Tuilage. 2 383 tests / 356 suites et 28 scripts réussis ; santé 5/5, certificat/configuration
conservés. Geste natif observé et usage confirmé par l’utilisateur. Preuves partielles :
réglage et Échap non enregistrés en natif ; revue non admise par Bridget. Commit local.
Reçu : specs/143-glisser-direct/validation.md.

Session144 : effets réglables indépendants de macOS et aperçu réel de destination, code intégré, poussé, installé et activé. Huit glissers Chrome normaux réussis, source stable et restauration8/8. Qualification de titre44 points, groupe racine Electron et bande Chrome sans action/enfant ; aucun geste natif repris tardivement. Suite2416 tests/360 suites et28 scripts réussis. Audit V15 révision1 pass/release_blocked=false ; revue indépendante non admise. Stabilité Firefox confirmée par l’utilisateur ; repli contour entre écrans explicite. UUID76B3E44F-DB41-3DF5-BECE-7849353D4880, PID30412, santé5/5,28 affectations et configuration conservées. Aucune nouvelle release. Reçu : specs/144-effets-reglables/livraison.md.

Session145 installée : vraie destination entre écrans après fin native marquée, maintien logique du geste et restauration au clavier. Masquage des fenêtres déjà parkées corrigé.2420tests/362suites et28scripts réussis, huit parcours natifs. UUID833B2A78-2083-37FB-9355-4F14B488010F, PID85334, santé5/5 ; codeedd99a41 intégré/poussé. Revue distante refusée ; limites et preuves : specs/145-apercu-entre-ecrans/livraison.md.

Session146 installée : premier placement tuilé direct et découverte transitoire bornée.2425tests/363suites et28scripts réussis ; iTerm observé sans trajet animé, ajustements natifs AppKit explicités. UUID758AD9DB-B909-3E17-80FC-512675038D50, PID23980, santé5/5 ; sourceee218ff0 intégrée/poussée. Revue distante refusée. Reçu : specs/146-placement-initial/livraison.md.

Session147 installée : intermittence iTerm2 reproduite malgré la politique directe146 ; position avant taille au premier placement. Dix CmdN vérifiés, aucune variation de taille observée à l'origine, cibles exactes et stables au moins7,308s.2431tests/364suites et28scripts réussis. UUID703A4229-EBC7-3114-A08F-8A998776135E, PID90574, santé5/5 ; source6423057b intégrée/poussée. Premières surfaces macOS et ajustements à destination restent possibles. Revue distante refusée ; preuves et limites : specs/147-placement-initial-stable/livraison.md.

Session148 installée : Cmd+Tab ne confond plus acquisition indisponible et liste vide ; quatre essais au plus partagés entre ouverture/rechargement, statut explicite et Tab pour reprendre.2438tests/365suites et28scripts verts ; seize acquisitions natives après chargement, toutes à12fenêtres. UUIDA7AED9D8-6D65-334C-A58F-8C4FE15EDDA9, PID73795, santé5/5. Source747e8122 intégrée/poussée, configuration/signature conservées. Revue distante refusée et incident signalé à bridge1016 (reçu de remise en cours). Ancienne branche147 et binaires/cache inutiles nettoyés. Reçu : specs/148-cmdtab-liste-fiable/livraison.md.

Session149 installée et intégrée : résultats finaux des transitions réintégrés aux protections, relevés du producteur/barre et callbacks de cadre en arrière-plan, sauvegarde périodique asynchrone, reprises bornées et contexte clavier révoqué sans pointeur de session.2459tests/372suites et28scripts verts ; trois revues traitées. Trois essais natifs lents sur la dernière source : pauses63–83ms contre517–579ms avant ; limites conservées. Source901ed35d, UUID723B2205-C1F6-3EC2-9F63-E747FE9992CA, PID27444, santé5/5 ; configuration/signature conservées. Main publié ; ancienne branche148, build et binaires temporaires retirés. Worktree actif, retour arrière utile, originaux et dossiers de revue protégés conservés. Preuves partielles du clavier physique. Reçu : specs/149-placement-reactif/livraison.md.

Session150 installée et intégrée : ⌘E global BTT ouvre ou ramène Finder dans la stage sous la souris, indépendamment du focus, via launch --here --mouse. Destination native explicite, y compris sans fenêtre et vers une stage vide.2461tests/373suites verts, revue traitée ; quatre parcours API BTT et cadre réel vérifiés, clavier physique non enregistré. Source459d653f, UUIDDA4F188C-6530-3377-8E48-651BC315E227, PID12688, santé5/5 ; configuration/signature conservées. Un seul ⌘E actif, ancien déclencheur et adaptateur retirés. Branche149 locale/distante et build supprimés, worktree actif/retour arrière/symboles/preuves conservés. Reçu : specs/150-raccourci-finder/livraison.md.

Session151 installée : Ctrl + glisser gauche déplace depuis tout le contenu ; Ctrl + Alt + glisser gauche redimensionne, deux réglages dans Tuilage. Source et voisines via écrivain unique, clic sans glisser rejoué avec une source CG privée ; conteneur Notification Center filtré.2480tests/375suites et28scripts verts, revues traitées et cinq parcours natifs sur fenêtres fictives. UUID1D14C437-8C8B-357A-BB20-50B016B79EBF, PID29631, santé5/5. Configuration/signature conservées ; appuis physiques, réglages et menu contextuel non enregistrés. Reçu : specs/151-gestes-modificateurs/livraison.md.

Session152 installée : sens des transitions selon le rail, deux captures temporaires bornées,
placement final unique, focus après mouvement.2497tests /378suites et25ciblés verts.
Neuf animations sur dix mesurées :294–356ms ; une bascule directe sous dépassement.
UUID D4E23DD7-5D40-3E0B-AB46-FB88A8AA0318, santé5/5, certificat/configuration conservés.
Preuves natives au clavier vérifiées ; GPU non mesuré. Reçu : specs/152-sens-animations-stages/validation.md.
Intégration152 : source71dc794d, main4ba9ec6f poussé ; branche152 et deux worktrees de revue supprimés, build1,39Gio et exécutables de test retirés. Worktree actif détaché, retour arrière et originaux conservés ; santé5/5 après nettoyage.

Session153 installée : copie figée sous le pointeur pendant le glisser natif ouCtrl+glisser, visibilité85% ettaille50% par défaut, rendu/visibilité/taille dansEffets. Capture unique bornée, préparation300ms puis repli visible, fin du visuel immédiate etpreuveCG/PID du mouvement.2512tests /380suites verts ; première revue traitée. UUIDB755B94B-02A3-3709-8885-D7C3E9018F38, PID23423, santé5/5, certificat/configuration conservés. Gestes natifs et passage entre écrans vérifiés sur fenêtres fictives ; réglagesUI non capturés. Preuves à sixétapes vérifiées. Reçu : specs/153-apercu-glisser-translucide/validation.md. Intégration et nettoyage en cours.

Dernier contrôle153 : UUID89D4F279-C3AC-3320-9CD3-2F8E138E1B6D, PID73065, santé5/5.2512tests /380suites verts après les derniers gardes ; deux revues traitées. La stage validation153final est conservée car Finder21825 y est présent. Les essais tardifs concurrents sont exclus des preuves. Aucune troisième revue des derniers gardes n'est revendiquée.

Clôture153 : sources072e628a intégrées et poussées, branche153 locale/distante supprimée, deux worktrees/branches de revue retirés après vérifications. Build1,38Gio, sixexécutables et deuxapps fictives nettoyés. Santé5/5 après nettoyage. Worktree actif détaché, installation/retour arrière/originaux conservés ; stageoccupée parFinder préservée. Le commit de clôture ne change que la documentation.

Session 155, développement local du 10 novembre 2026 : version unique et commit du build,
gardes AX, journal sans coordonnées des clics, complétion zsh, couverture et vérification
GitHub à la demande. 2538 tests / 387 suites et 28 scripts réussis. 366 lignes conservées
dans ce journal. Publication et installation à venir après compléments D1/D2/D3/D8.

Session 155 livrée le 10 novembre 2026 : Apache-2.0, Launcher compatible et édition/reset
par clé, identité du build, gardes AX, complétion zsh, couverture, vérification de version
à la demande ; CI manuelle seulement, 21 diaporamas archivés puis retirés du suivi.
2549 tests / 388 suites et 29 scripts ; V15 pass 14/14 ; contre-revue partielle sans bloquant.
0.14.0 publiée, DMG/SHA retéléchargés identiques ; PID 59138, santé 5/5, certificat et
configuration conservés. Code 3e324502, UUID 5399441F-1977-3F85-88AB-3A88C1470BCC.
Worktree/branche 155 et build nettoyés, preuves/rollback conservés. Reçu :
specs/155-consolidation-projet/validation.md.

Session 156 livrée le 14 novembre 2026 : rappel immédiat avant focus et compensation
en cas de refus final, fichiers récents hors rendu, observations AX bornées à quatre
applications, restauration des identités CG vérifiées, budgets de capture séparés et
fondu de sortie conservé, rail sans prise du clavier et diagnostics moins bruyants.
2560 tests / 391 suites et 29 scripts réussis ; contre-revue traitée.
Code 57b9e6ae intégré et poussé, 0.14.0 active, PID 62557,
UUID F38BCEF8-D412-3699-8761-D9E0C7A9AD05, santé 5/5.
Configuration et signature conservées ; aucune CI lancée ni nouvelle release.
Preuves natives partielles : outils sans permission de frappe ou de capture,
pas de diaporama visuel vérifié. Les essais temporaires sont retirés.
Build 1,4 Gio et worktree de validation 46 Mo nettoyés avec leur branche ;
retour arrière et traces utiles hors Git conservés. Reçu :
specs/156-fiabilite-quotidienne/validation.md.

Session 157, 17 novembre 2026. Le tuilage reprend les ratios précédents lorsqu'une
fenêtre voisine refuse la réduction imposée par une redistribution infaisable.
Les refus simultanés sont tous connus avant de redistribuer la place.
La restauration vérifie la génération et l'arbre courant. Après un échec d’activation, le sélecteur redemande le focus pour
la fenêtre qui avait effectivement le clavier sur macOS. Le fond transparent du centre de notifications et les décorations
de bordure ne masquent plus la transition de stage. Les vrais panneaux continuent
de masquer la partie de la scène qu'ils occupent.

Le scénario à quatre fenêtres retrouve les trois cadres initiaux lors d'une nouvelle
commande. Les tests couvrent aussi un changement de disposition entre deux refus,
un focus sur le deuxième écran et le masque du panneau. 2 564 tests Swift dans
391 suites et 29 tests de scripts réussis. La capture et la frappe simulée sont
refusées au processus de validation. Les contrôles visuels restent partiels.

La revue du code a identifié deux suites possibles : conserver les fichiers de
zones et de positions flottantes illisibles, puis raccourcir le verrou du
rechargement explicite de configuration. Ces évolutions restent des propositions.

Session 158, 17 novembre 2026. L'historique des zones et les positions flottantes
emploient la persistance JSON protégée du daemon. Une erreur de lecture conserve
l'original, déclenche sa mise de côté et empêche son écrasement. Après réparation,
les éditions repartent du contenu sur disque. Une suppression de zone refusée
préserve la miniature. Les fichiers historiques existants gardent leur format.

La commande de rechargement prépare la configuration hors du verrou des lecteurs.
Les commandes explicites restent sérialisées. Une lecture automatique commencée
avant la commande ne peut publier une ancienne configuration. Un changement du
fichier principal ou des règles pendant le chargement invalide la tentative.
Dans un essai macOS où le journal est retenu pendant 250 ms, la lecture de la
configuration active passe de 256 ms à moins de 0,1 ms. Cette mesure porte sur
un lecteur concurrent et ne mesure pas la durée totale du rechargement.
Les quatre régressions couvrent les deux historiques, l'attente du lecteur et le
remplacement à taille et date identiques. 2 568 tests Swift et 29 tests de scripts réussis.
La contre-revue a conduit à étendre le test du lecteur à un fichier modifié
pendant l'attente et à vérifier le refus de suppression transmis au sélecteur lorsque le fichier est illisible.

Session 159, 24 novembre 2026. Correctifs issus de l'analyse des 70 175 événements et journaux du 17 au 24 novembre :
(1) `AXWindowIndexCache` mémorise les fenêtres CG non-AX persistantes (après 1 s, TTL 30 s) pour éviter la ré-énumération répétée de 256 enfants AX à chaque tick, et pose le délai AX de 0,5 s directement sur les éléments fenêtres ;
(2) `DisplayParkingService` réutilise les stages vides portant un ancien `previousFocusedWindowID` et purge les résidus automatiques vides et anonymes `-recovered-` / `-restored-` tout en préservant les stages renommées, occupées ou actives ;
(3) `TickScheduler.suspend()` abandonne la demande pré-veille à la mise en veille et au verrouillage pour supprimer les latences gonflées au réveil ;
(4) `AXWindowFrameWriter.focusOnOtherSpace` retente le focus en invalidant l'index AX et tente `WindowKeyFocus.makeKey` sans jeton distant, `focus` tente `AXMain` sur échec de `AXFocusedWindow`, et `WindowBookmarkCommandService` ne rejoue pas au rollback les fenêtres dont le placement a échoué ;
(5) `RestoreSafetyService.unhideAll()` classe comme obsolètes les fenêtres retirées en mémoire d'applications visibles sans Space SkyLight (ex. AlDente) ;
(6) suppression des coordonnées de clic brutes sur `stderr` (`titlebar-context-menu`) et dans `modifier_gesture.started` ;
(7) garde par jeton de génération et renommage atomique dans `ZoneThumbnails` contre les miniatures orphelines lors d'une suppression en cours de capture ;
(8) lecture de la fenêtre focalisée hors du fil principal à l'ouverture du lanceur.
Revue indépendante traitée (garde d'époque sur `TickScheduler.suspend()`, test de suppression pendant l'écriture détachée de `ZoneThumbnails`, propagation du statut de persistance dans `ZoneHistory.setThumbnail`).
2 578 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 160, 24 novembre 2026. Optimisation Lot A — réduction des réveils au repos et des ticks à vide :
(1) Notifications événementielles `.roadieConfigDidReload` (`ConfigReloadService`), `.roadieSnapshotDidPublish` (`DaemonSnapshot`) et `.roadieThumbnailsDidUpdate` (`RailThumbnailStore`) ;
(2) `TargetSearchHotkey` et `RoadieCommandHotkeys` passent en événementiel (réglages, rechargement config, watcher vnode, `kTISNotifySelectedKeyboardInputSourceChanged`) avec cache `currentLayoutTable()` par identifiant `TISInputSource` (suppression des 5 timers à 2 s et des 640 `UCKeyTranslate`/2 s) ;
(3) `BorderController`, `FocusFollowsMouseController` et `TargetModeRuntimeController` suppriment le polling permanent au repos (suivi bordure sur publication snapshot / focus / espace / écran + timer temporaire uniquement pendant un drag en mode monolithique ; `FocusFollowsMouse` sans timer quand désactivé et sur mouvement souris quand activé ; style `TargetMode` sans timer 100 ms) ;
(4) `RailController` remplace le timer de survol 80 ms par un suivi `.mouseMoved` coalescé + timer armé seulement pendant un drag ou un auto-masquage en cours, et passe le rafraîchissement périodique des vignettes à 5 s avec tolérance (coupé quand tous les panneaux sont repliés/masqués) ;
(5) `TickScheduler` et `roadied` évitent les 3 sondes `deadline:window_discovery` quand l'application activée possède déjà une fenêtre gérée connue, et ne déclenchent plus un tick `drag` après un simple clic sans déplacement (`hasPendingDraggedGesture`).
Revue indépendante traitée : initialisation de `lastMousePoint` à l'activation de `FocusFollowsMouseController`, gardes `started`/`lifecycleGeneration` contre les tâches différées après `stop()` (`FocusFollowsMouseController`, `BorderController`, `RailController`), surveillance du dossier parent avec `observedFile` pour résister à une suppression/recréation du fichier de config, et filtrage de l'écho de révision sur `.roadieSnapshotDidPublish`.
2 583 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 161, 24 novembre 2026. Optimisation Lot B — maîtrise mémoire et surfaces graphiques :
(1) `CGImage.detachedSRGBBitmapCopy()` détache en sRGB 8 bits CPU les vignettes issues de `SCScreenshotManager` dans `RailThumbnailStore` et les recadrages `window.cgImage.cropping(to:)` dans `ZoneThumbnails` (libération immédiate des `IOSurface` WindowServer non-purgeables `PURGE=N` et encodage PNG de `ZoneThumbnails` déplacé hors du fil principal) ;
(2) `SCStreamConfiguration` configuré en `32BGRA` / `sRGB`, bornes mémoire LRU sur `ZoneThumbnails.images` (32), `RailThumbnailStore.detailed` (24 / 180 s), `RailThumbnailStore.icons` (64, sans `lockFocus()`) et `StageCardView.appIconCache` (64, avec `proposedRect` 64×64) ;
(3) `BorderView` passe au rendu vectoriel `CAShapeLayer` + sous-vue pastille dédiée (suppression du tampon bitmap plein-cadre CoreAnimation) et `BorderPanel`/`RailPanel`/`RailDragGhostWindow` fixés en `colorSpace = .sRGB` (évite les tampons 16 bits HDR `RGhA`).
2 585 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 162, 24 novembre 2026. Optimisation Lot C — placement BSP prédictif sous contraintes de taille minimale :
(1) `LayoutRequest.minimumSizes` transmis à `BSPTree.place(in:innerGap:minimumSizes:)` (`SpatialBSPLayoutStrategy`) : agrégation ascendante exacte O(n) (`SizedTree`) contraignant les étendues enfants aux bornes minimales composées (avec `splitGap` et `minimumChildExtent`) quand elles tiennent dans le conteneur (en préservant les ratios déjà conformes et le repli d'origine en cas d'infaisabilité) ;
(2) `LayoutMaintainer.treeMinimums` (minimums confirmés selon tous les invariants Spec043 : refus confirmé, PID, bundleID, scope, invalidation sur réduction utilisateur) est synchronisé dans `SnapshotProcessState` et appliqué dans `SnapshotService.reconciledTree` (avec `outerGaps`) lors de l'insertion d'une nouvelle fenêtre, ainsi que transmis à `LayoutRequest.minimumSizes` dans `layoutPlan` et `previewPlacements` (parité complète aperçu/placement réel, y compris au-delà du plafond de ratio 0,95).
Revue indépendante traitée (4 rondes) : prise en compte de `outerGaps` dans `reconcileTrees`, agrégation ascendante exacte O(n) (`SizedTree`) incluant `splitGap` et `minimumChildExtent`, alimentation de `minimumSizes` dans `layoutPlan` pour la parité avec `previewPlacements`, vérification réelle de la purge après destruction dans `Spec051HighFindingsTests`, et retrait de l'heuristique sur la stratégie héritée sans arbre `BSPLayoutStrategy` (`.bsp`, migrée vers `.spatialBsp`).
2 590 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 163, 24 novembre 2026. Optimisation Lot D — réactivité du lanceur, `restore.snapshot_written` et bruit drag :
(1) `AlfredWorkflowIndex` ajoute `PreparedSnapshot` (workflows, entrées et déclencheurs pré-calculés hors du fil principal, y compris `icon(for:)`), `cachedSnapshot` (O(1) sous verrou distinct sans I/O disque) et `refreshAsync` (relecture hors du fil principal avec coalescence des demandes concurrentes) ; `TargetModeRuntimeController` préchauffe les workflows au démarrage, sert immédiatement le cache à l'ouverture (0 ms d'I/O sur `@MainActor`) et bascule atomiquement la génération sur `@MainActor` via `LauncherSearchContext.loadWorkflows` en invalidant les réponses/processus Script Filter et `AlfredScriptFilterCache` des workflows modifiés ;
(2) suppression de la double lecture disque synchrone de `LauncherHistoryStore().load()` dans `TargetModeRuntimeController.launcherContext` et passage de `TargetOverlayWindow` en `colorSpace = .sRGB` (évite les tampons HDR 16 bits plein écran à chaque ouverture du lanceur) ;
(3) `RestoreSafetyService.writeSnapshot` trie les fenêtres par `windowID` et n'écrit plus `restore.json` (ni `restore.snapshot_written`) sur simple changement d'ordre Z (focus) ou de titre dynamique lorsque l'ensemble de fenêtres et leurs cadres visibles sont inchangés ;
(4) `WindowDragReorderController` (`DropPreviewController`) ne crée plus de tâche `@MainActor` ni d'événement `drag.real_unprepared` lors des glissers ordinaires hors barre de titre (`pressWindow == nil`).
Revue indépendante traitée (3 rondes) : mise en cache des entrées/déclencheurs pré-calculés (suppression des `fileExists` d'icônes sur `@MainActor`), bascule atomique sur `@MainActor` avec génération par workflow sur les callbacks/`rerun` et contrôle atomique génération+écriture sous le verrou d'`AlfredScriptFilterCache`, invalidation ciblée des workflows modifiés/retirés et couverture de coalescence concurrente.
2 593 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 164, 24 novembre 2026. Optimisation Lot E — fluidité des animations AX, réparation post-refus sans latence et maîtrise des surfaces graphiques :
(1) `WindowFrameUpdate.isIntermediateAnimationFrame` + `AXWindowFrameWriter.writeIntermediate` : les images intermédiaires d'animation suppriment le double redimensionnement `sizeBefore`/`sizeAfter` (au plus une écriture `AXPosition` et/ou `AXSize` si modifié de > 0,5 pt), conservent la garde fraîche `AXFullScreen` et la relecture groupée du cadre observé (jamais de taille fictive sur refus ou clamp silencieux), sans polluer `WrittenFrameRegistry`, tout en préservant le contrat Spec043 complet sur l'image finale ; `InteractiveFrameDispatcher` protège les lots finaux contre l'écrasement par une image intermédiaire ;
(2) `FrameTransitionRuntime` passe sa cadence de publication de 30 Hz à 60 Hz (`frameInterval = 1/60`), prépare toutes les commandes du lot avant de démarrer `EffectAnimator` (garde `isScheduling` contre les completions synchrones), déclenche immédiatement la soumission finale dès achèvement d'`EffectAnimator` et clôture la session dès que le dispatcher redevient inactif (sans attendre le tick suivant), et expose `onTransitionEnded` câblé dans `roadied/main.swift` (avec `onFinalResult`) vers `TickScheduler.rearm()` pour lancer immédiatement l'échéance `refusal_confirm` (+100 ms) au lieu d'attendre ~1 s ;
(3) `LayoutMaintainer.applyPass` classe en `immediateWindowIDs` les fenêtres d'une passe de réparation `minimumRepairs` de la génération courante, éliminant la seconde animation de ~360 ms après un `layout_clamped` ;
(4) `RailThumbnailStore.captureScene` et `captureDragSource` détachent leurs `CGImage` via `detachedSRGBBitmapCopy()`, et les panneaux overlay restants (`WindowSwitcherPanel`, `OverviewPanel`, `StageScenePanel`, `DragPointerPanel`, `DropPreviewOverlayWindow`) sont fixés en `colorSpace = .sRGB`.
Revue indépendante traitée : préparation complète du lot avant lancement `EffectAnimator` avec garde `isScheduling`, conservation de la garde fraîche `AXFullScreen` et relecture du cadre réellement observé sur les images intermédiaires.
2 599 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 165, 24 novembre 2026. Optimisation Lot F — suivi 60 FPS de la bordure active, échos intermédiaires et souplesse en fin de course :
(1) `SnapshotProcessState.republish(frames:)` publie `.roadieWindowFramesDidRepublish` hors verrou (sans réveiller `RailController`) et `BorderController` suit synchroniquement sur `@MainActor` via `cachedGestureSnapshot()` (O(1), 0 IPC AX, `setFrame(..., display: false)` sur `BorderPanel` vectoriel) : la bordure active glisse désormais à 60 FPS collée à la fenêtre pendant les animations et redimensionnements natifs ;
(2) `WrittenFrameRegistry.recordIntermediateEcho` enregistre uniquement l'historique d'écho des frames intermédiaires (avec `PlacementGeneration.outsideBudget`, déduplication `readBack`/`requested` et consultation prioritaire de l'historique dans `classifyLocked`), sans toucher au budget ni aux refus : élimine les faux `layout_app_response_accepted` et les retours en arrière d'1 image `CGWindowList` en fin d'animation ;
(3) `EffectAnimator` expose `addTickObserver`/`removeTickObserver` en fin de `tick()` et `FrameTransitionRuntime` s'y verrouille en phase (0 ms de gigue inter-timers, timer de garde-fou à 0,1 s hors `StageSceneTransition`) ;
(4) `FrameTransitionRuntime` évite le double `AXSize` final (`preservesSize = true`) sur les déplacements/échanges purs dont la taille observée correspond déjà à la cible à 0,5 pt près et qu'aucun lot intermédiaire ne peut encore modifier (`!current.dispatcher.mayChange(latest)`), tout en conservant `AXPosition` + relecture + enregistrement Spec043 ;
(5) `LayoutMaintainer` suit `immediateRepairGenerations` pour que le repli `incompatible_neighbour_minimum_restored` soit lui aussi immédiat (suppression de l'animation retour de ~268 ms).
Revue indépendante traitée : garde `!current.dispatcher.mayChange(latest)` sur le passage en `preservesSize` final avec test de concurrence dédié.
2 603 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 166, 24 novembre 2026. Optimisation Lot G — budget adaptatif des animations lentes, bascules de stage sans `AXSize` redondant et suppression des rejets parasites de `layout.preparation` :
(1) `InteractiveFrameDispatcher` mesure la durée réelle des lots par PID (`lastWriteDuration(for:)`) et filtre les lots intermédiaires en attente via `allowIntermediateStart` ; `FrameTransitionRuntime` coupe les écritures intermédiaires tardives sur un PID lent (> 40 ms) dès que sa durée mesurée dépasse le temps restant avant l'échéance (`shouldRunIntermediate`), évitant aux redimensionnements Electron/web 5K (ex. T3 Code) d'empiler +200–450 ms au-delà de la fin d'animation tout en gardant 60 FPS sur les apps rapides ;
(2) `FrameTransitionRuntime.optimizedFinalCommands` factorise le passage en `preservesSize = true` (si taille inchangée à 0,5 pt près et `!mayChange`) et l'applique aussi à `StageSceneTransition` : le déparquage de fenêtres lors d'un changement de stage évite le double relayout 5K (`sizeBefore`/`sizeAfter`), supprimant les dépassements `effects.scene_degraded` ;
(3) `SnapshotProcessState` distingue `stateMutationRevision` (invalidations, écritures, destructions, publications producteur) de `publicationRevision` (toute publication) : une lecture seule de `BorderController`/`RailController`/`WindowSwitcher` pendant `prepareTick()` n'invalide plus l'observation du producteur (suppression des backoffs 50+100+200 ms après les bascules de stage).
2 606 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 167, 24 novembre 2026. Optimisation Lot H — observation AX rapide (cache volatil arrière-plan, invalidation par PID, work-stealing) et reprise anticipée de quarantaine :
(1) `AXAttributeCache.reusableAttributes` évite tout appel AX sur les fenêtres d'arrière-plan stables et immobiles (non focalisées, cadre CGWindow inchangé à 0,5 pt près, TTL volatil 2 s, invalidées immédiatement sur tout événement AX du PID via `invalidateVolatile(pid:)`) ; les fenêtres du PID actif, précédemment focalisées, neuves ou déplacées restent toujours relues fraîches ;
(2) `AXAttributeCache` et `AXWindowIndexCache` isolent les invalidations par PID (`pidClock`) : un événement sur une application pendant un relevé global n'efface plus le cache des autres applications ;
(3) `LiveSystemSnapshotProvider.windows()` exclut `roadied`/`com.apple.WindowManager` de `requiredWindowIDs`, n'envoie dans `observeWindowGroups` que les fenêtres candidates au tuilage et passe au work-stealing dynamique (jusqu'à 8 workers IPC) pour qu'une application lente ne retienne plus les applications rapides ;
(4) `AXUnresponsiveApps.markResponsive(_:)` sort immédiatement de quarantaine une application qui émet à nouveau une notification AX vivante dans `AXWindowEventObserver`.
2 610 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 168, 24 novembre 2026. Optimisation Lot I — ouverture instantanée du lanceur (`Cmd+Space`) :
(1) `SnapshotProcessState.recentSnapshot` et `SnapshotService.readerSnapshot` ajoutent `reuseAnyRecent: Bool = false` permettant à `TargetModeRuntimeController.startTargetsSearch` (`followFocus: false`) de réutiliser un relevé `followFocus: true` déjà publié et valide (0 IPC AX, sans mutation d'état ni impact sur `sharedSnapshot(followFocus: false)`), tout en lançant la lecture du focus et le préchargement disque en parallèle ;
(2) `PreloadedLauncherStores` précharge hors `@MainActor` (`Task.detached`) les 8 stores JSON (`stages.json`, classement, abréviations, projets, mémoire, historique, vues, position) et les panneaux Réglages Système en parallèle de l'acquisition snapshot, supprimant les lectures/décodages disque synchrones sur `@MainActor` ;
(3) `TargetSearchSession` supprime le double `render()` synchrone avant `first_draw` lorsque aucun scan à l'écran ne tourne (`expectsOnScreenScan == false`, `finishLoading()` ne redessine plus quand `isLoading` est déjà faux) ;
(4) `TargetOverlayPresenter.initialOverlayFrames` / `missingOverlayFrames` n'allouent au lancement du lanceur seul que la fenêtre overlay de l'écran portant la barre et créent paresseusement les fenêtres des autres écrans dès qu'un badge ou un aperçu fantôme y apparaît.
2 612 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 169, 24 novembre 2026. Sortie automatique du zoom lorsqu'une nouvelle fenêtre (ou une voisine) prend le focus sur n'importe quel tick (`safety`, `deadline:window_discovery`, événements AX) :
- `LayoutMaintainer.focusedHiddenRestore` retire le filtre restrictif sur `cause` (`didActivateApplication`/`AXFocusedWindowChanged`/`AXWindowCreated`) dès que le focus système réel (`systemFocusedWindowID`) confirme la fenêtre visible hors zoom, et détecte dès la première passe une nouvelle fenêtre hors intent de zoom ayant pris le focus entre le relevé et l'application (évite qu'une application lancée à froid comme iTerm2 reste posée à sa taille initiale puis masquée hors écran sur une stage zoomée).
2 614 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 170, 24 novembre 2026. Optimisation Lot J — sélecteur `Cmd+Tab` instantané même sous charge :
(1) `WindowSwitcherService.load()` réutilise le relevé `followFocus: true` déjà chaud (`readerSnapshot(followFocus: false, reuseAnyRecent: true)`), précharge `stages.json` (avec garde `fileModificationStamp`) et la fenêtre focalisée (`focusedWindowReader()`) en parallèle hors `@MainActor` sous `withTaskCancellationHandler`, et déplace `SpaceProbe.windowsWithoutSpace` hors `@MainActor` ;
(2) `WindowSwitcherWindowAccess.states(pid:windowIDs:)` réutilise `AXWindowIndexCache` quand il couvre les fenêtres demandées, désactive le crawl de 256 enfants (`discoverAttachedSheets: false` dans `AXApplicationWindows`) pour les fenêtres d'autres Spaces, et groupe `kAXMinimized`/`kAXTitle`/`AXFullScreen` en un seul appel `AXUIElementCopyMultipleAttributeValues` ;
(3) `WindowSwitcherController` affiche sous charge (> 60 ms) la liste provisoire strictement en mémoire (`provisionalLoad()`, 0 IPC AX, 0 lecture disque) puis la rafraîchit sans perdre la sélection dès l'arrivée du relevé frais (et signale `acquisitionUnavailable` pour reprise en cas d'échec), et détecte le relâchement de `⌘` / `Maj` en < 1 ms via des moniteurs `.flagsChanged` (le timer 50 ms restant en secours).
2 618 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 171, 24 novembre 2026. Optimisation Lot K — cache AX arrière-plan 15 s, ouverture du lanceur sans IPC LaunchServices et frappe fluide :
(1) `AXAttributeCache.volatileTTL` passe de 2 s à 15 s (les fenêtres d'arrière-plan stables restent servies en 0 IPC AX entre actions espacées de 5–15 s, tout en restant invalidées immédiatement par `AXWindowEventObserver` par PID, tout changement de cadre CG > 0,5 pt et tout focus) ;
(2) `RunningApplicationsCache` maintient par PID les applications ordinaires sur notifications `NSWorkspace` (`didLaunch`/`didTerminate`/`didActivate`), supprimant l'appel synchrone `NSWorkspace.shared.runningApplications` (13–23 ms d'IPC LaunchServices sur `@MainActor`) à chaque ouverture de `Cmd+Space` ;
(3) pré-pliage unique à la construction sur `LauncherApp.preparedNames`, `LauncherSystemCommand.preparedTitle`/`foldedKeywords`, `LauncherBookmarkIndex.Entry.normalizedURL`/`foldedTitle` et calcul unique par frappe de `LauncherMatch.Query` + `needleLetters` dans `LauncherList`, `LauncherSystemCommand.matches`, `LauncherBookmark.matches` et `LauncherWebHistory.matches` (supprime les milliers d'appels `String.folding` synchrones sur `@MainActor` à chaque touche).
2 620 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 172, 24 novembre 2026. Optimisation Lot L — drag propre, transitions haute définition, mémoire au repos et purge douce des anciens scopes :
(1) `DropPreviewEngine.makeContext(preferCachedSnapshot: true)` réutilise le relevé gestuel publié (0 IPC AX) dans `WindowDragReorderController.handleMouseDown` pour préparer `pending` avant le seuil de 8 px des glissers rapides ; `RailController.acceptMouseDown` continue de filtrer les doubles livraisons AppKit sans journaliser de bruit disque répétitif (`drag.duplicate_press`) ;
(2) `RailThumbnailStore.sceneCapturePixelBudget` passe de 2 Mpx à 1,2 Mpx (~40 % plus rapide et moins gourmand en mémoire sur 4K/5K) et `StageSceneTransition.targetCaptureBudget` passe de 120 ms à 180 ms (réduit `effects.scene_degraded: target_late`) ;
(3) maîtrise mémoire au repos : `LauncherIconRaster` passe en cache LRU borné à 160 entrées (préchauffage borné à 40 apps en priorisant les apps ouvertes, `autoreleasepool` sur la file de fond, `purgeTransientThumbnails()` appelé à la fermeture de la barre dans `TargetOverlayPresenter.cleanup()`) ; `RailThumbnailStore` réduit `detailedMaxCount` (24 → 12), `detailedRetention` (180 s → 90 s) et enveloppe `detachedSRGBBitmapCopy()` dans `autoreleasepool` ;
(4) `DisplayParkingService.pruneDisconnectedEmptyUnnamedScopes` purge automatiquement les scopes fantômes d'écrans débranchés dont tous les stages sont 100 % vides, sans nom personnalisé, sans groupe, sans focus, sans stage parqué en attente et sans pin/bookmark/label associé (préservant intégralement tout bureau nommé, occupé ou branché).
2 624 tests Swift dans 391 suites et 29 tests de scripts réussis.

Session 173, 24 novembre 2026. Spec 157 — Ergonomie du rail, des écrans et du Picture-in-Picture :
(1) `StageCardView` affiche une rangée horizontale centrée des icônes des applications distinctes présentes dans chaque stage (modes `stacked`, `parallax`, `mosaic`, pas `icons-only`), en préservant la bordure blanche plein écran natif, les coins blancs du zoom Roadie et la géométrie/légende de la carte ; réglable via `fx.rail.show_app_icons_row` (défaut `true`) dans **Paramètres > Rail** (`RailSettings`, `RailVisualConfig`, `SettingsCatalogRail`) ;
(2) `DisplayCommandService.swap` (`roadie display swap [N|left|right|up|down]`) échange atomiquement les stages actives de deux écrans en une touche (noms, modes, `bspTree`, groupes, focus, pins et placement en un seul `CommandPlacement`), et `StageCommandService.pruneEmpty` (`roadie stage prune-empty`) supprime sur l'écran actif les stages inactives, vides, non parquées et non nommées (préservant toujours les stages nommées) ;
(3) ces deux actions ainsi que « Égaliser les proportions » (`roadie balance`, sur tout écran) sont accessibles dans le menu contextuel du NavRail (`RailController`) et dans le Lanceur (`LauncherSystemCommands` : `roadie-balance`, `roadie-display-swap`, `roadie-prune-empty`) ;
(4) `SnapshotService.isPictureInPictureWindow` maintient automatiquement en flottant les fenêtres Picture-in-Picture (`com.apple.PIPAgent` et fenêtres d'incrustation des navigateurs, hors plein écran natif), contrôlé par `tiling.float_picture_in_picture` (défaut `true`) dans **Paramètres > Tuilage** et surchargeable par une règle utilisateur `action.manage = true`.
2 633 tests Swift dans 392 suites et 29 tests de scripts réussis.

Session 174, 24 novembre 2026. Ajustement Spec 157 — icônes du NavRail sous les vignettes, en perspective et cliquables :
(1) `StageCardView.appIconsRowLayout()` place désormais la rangée d'icônes d'applications directement **en dessous** de la vignette (`rawFront.minY - 6 - rowHeight`), sans capsule opaque par-dessus l'aperçu, et applique la même transformation `parallaxTransform` en mode `parallax` (parallèle au bord inférieur incliné de la vignette) avec ombre douce ;
(2) `StageCardView.appIconMember(at:)` inverse la matrice de perspective pour le hit-testing exact ; cliquer sur une icône d'application déclenche `.focusStageWindow(stageID, windowID, bundleID)` (ou `.focusNativeFullscreen` si plein écran natif) sans démarrer de drag ;
(3) `StageCommandService.switchAndFocus` (appelé hors `@MainActor` depuis `RailController`) bascule sur la stage ciblée, sort d'un éventuel zoom Roadie portant sur une autre fenêtre de cette stage, et donne directement le focus clavier à l'application cliquée (y compris lorsque la stage est déjà active).
2 637 tests Swift dans 392 suites et 29 tests de scripts réussis.

Session 175, 24 novembre 2026. Agrandissement et réglage de taille des icônes sous les cartes du NavRail :
(1) `fx.rail.app_icons_row_size` (défaut `26` pt, plage `14...40` pt) ajouté dans `Config.swift`, `RailSettings.swift`, `RailVisualConfig.swift` et `SettingsCatalogRail.swift` (Paramètres > Rail) ;
(2) `StageCardView.appIconsRowLayout()` passe la taille par défaut à `26` pt et compense partiellement la compression horizontale `cos(angle)` en mode 3D `parallax` (`min(1.35, 1 / sqrt(xScale))`), tout en conservant l'inclinaison en perspective, le hit-testing cliquable et la séparation avec la légende.
2 637 tests Swift dans 392 suites et 29 tests de scripts réussis.

Session 176, 24 novembre 2026. Spec 158 (Lot 1) — Performance, fluidité, mémoire et hygiène de compilation :
(1) `AXWindowFrameWriter.setFrames(_:generation:isCurrent:)` parallélise les écritures AX par `pid` distinct via `DispatchQueue.concurrentPerform` (ordre intra-PID et cycle `AXEnhancedUserInterface` strictement préservés, sans surcoût pour 1 PID) ; `SpyAXFrameIO` sécurisé par `NSLock` dans `ReactiveTilingAXTests` ;
(2) `SharedAppIconCache` unifie les icônes nettoyées de `StageCardView` et les cartes de repli de `RailThumbnailStore` (bitmaps sRGB 64×64 détachés, pré-scan du périmètre court-circuitant le BFS pour les bords déjà transparents, éviction progressive du quart le plus ancien au-delà de 64 entrées) ;
(3) `RailPanel.render(...)` réutilise en place `StageCardView`, `RailHeaderView` et `FixedHeightSpacer` lorsque la structure correspond, et réutilise les cartes par `StageID` lors d'une réorganisation ;
(4) `OverviewWallpaper` borne ses miniatures à 4 entrées et expose `purge()` (appelé dans `OverviewController.hide()` avec `CIContext.clearCaches()`), `OverviewPanel.dismiss` libère les images en fin de fondu et `RailThumbnailStore.captureDragSource` s'aligne sur `sceneCapturePixelBudget` (1,2 Mpx) ;
(5) `JSONPersistence` et `CommandSocketServer`/`CommandSocketClient` réutilisent des instances statiques `JSONEncoder`/`JSONDecoder` sur leurs chemins par défaut ; suppression des 3 `import RoadieCore` redondants dans `Sources/RoadieCore/` et déplacement de `currentRailSettings()` hors de `private extension SnapshotService`.
2 643 tests Swift dans 393 suites et 29 tests de scripts réussis.

Session 177, 24 novembre 2026. Spec 159 (Lot 2) — Maintenabilité, découpage modulaire et hygiène Swift 6 :
(1) extraction de `StageFocusRecallService` (`Sources/RoadieDaemon/StageFocusRecallService.swift`) unifiant les trois branches de focus et de rappel des fenêtres absentes dans `StageCommands.switchDisplay` (`focusOrRecallPreferred`, `focusOrRecallTarget`, `recallMissingWindows`, `missingFocusCandidates`) ;
(2) découpage modulaire sans perte de contenu : `Config.swift` (2 389 → 738 lignes) avec `ConfigTargetMode.swift` et `ConfigLoaderAndValidation.swift`, `TargetOverlayPresenter.swift` (3 920 → 900 lignes) avec `TargetSearchSession.swift` et `TargetOverlayInputAndViews.swift`, et `LayoutMaintainer+Models.swift` extrait de `LayoutMaintainer.swift` ;
(3) migration de `@unchecked Sendable` + `NSLock` vers `Sendable` strict + `OSAllocatedUnfairLock` sur `LayoutPreviewHold`, `InteractiveWritePermit`, `RailSettingsCache`, `PlacementGeneration` et `AXUnresponsiveApps` ;
(4) suppression de tous les avertissements de compilation restants dans `Sources/` (`WindowSwitcherWindowAccess`, `WindowTitleDragAccess`, `LauncherTerminal`, `RoadieScreenCoordinate`, `SearchBarRenderer`) et `Tests/` (`ReactiveTilingAXTests`, `Spec029ResizeTests`, `Audit022LotGTests`, `Spec061OverviewTests`, `Spec093WorkflowSafetyTests`, `Spec131BarCommandsTests`, `Spec131ReturnModifiersTests`, `Spec144FrameTransitionTests`, `TickSchedulerTests`).
2 648 tests Swift dans 394 suites et 29 tests de scripts réussis.

Session 178, 24 novembre 2026. Spec 160 (Lot 3) — Quick Wins WM & NavRail :
(1) `BSPTree` gagne `rotated90()`, `rotated(degrees: 90|180|270)` et `mirrored(.x|.y)`, exposés via `LayoutCommandService.rotate`/`mirror`, `CLICommandRouter` (`layout rotate 90|180|270`, `layout mirror x|y`), `LauncherSystemCommands` et le sous-menu « Transformer la disposition » du NavRail ;
(2) `WindowFrameWriting.close(_:)` (via `kAXCloseButtonAttribute` dans `AXWindowFrameWriter`) et `WindowCommandService.close(windowID:)` activent `roadie window close [WINDOW_ID]` (`implemented: true`) en CLI, lanceur et menu contextuel du rail ;
(3) `WindowCommandService.gatherApp(windowID:)` (`roadie window gather-app`) rassemble atomiquement dans la stage active toutes les autres fenêtres gérées (hors plein écran natif et épingles) de la même application avec mise à jour des arbres BSP source/cible et placement groupé ;
(4) `MouseFollower` (`focus.mouse_follows_focus`) est étendu à `StageCommandService.switchDisplay` et `DisplayCommandService.focus` ;
(5) `StageCardView.updateHoveredAppIcon(at:)` et `RailPanel.updateHoveredAppIcon(at:)` (branchés sur `RailController.updateRailHover()`) ajoutent un halo discret, un agrandissement léger (1,12×) et une infobulle dynamique `App — Titre` au survol des icônes d'application sous les vignettes du NavRail.
2 654 tests Swift dans 395 suites et 29 tests de scripts réussis.

Session 179, 24 novembre 2026. Spec 161 (Lot 4) — Quick Wins Switcher & Lanceur :
(1) ajout de `WindowSwitcherAction.summon` (rapatriement d'une fenêtre dans la stage active + mise à jour BSP + focus), surcharge de portée temporaire `scopeOverride` (`A` application courante / `D` écran courant) dans `WindowSwitcherModel`, et touches d'action directe `W/Q/M/H/S/A/D` dans `WindowSwitcherPanel` (hors champ de recherche, réglable via `switcher.action_keys_enabled`) ;
(2) création de `LauncherConverter` (conversions 100 % hors ligne d'unités longueur/masse/température/données/temps/vitesse, bases hex/bin/oct/dec et fuseaux horaires, réglable via `experimental.target_mode.calc_conversions`) ;
(3) ajout de la pipette de couleur native `NSColorSampler` (`LauncherColorFormat`, commande système `color-picker` copiant `#RRGGBB` et notifiant HEX/RGB/HSL) ;
(4) création de `LauncherEmojiCatalog` (catalogue bilingue FR/EN émojis + symboles macOS et typographie, `:…` / `emoji …`, réglable via `experimental.target_mode.emoji_picker`) ;
(5) création de `LauncherTimerService` (minuteurs et Pomodoro locaux thread-safe avec `OSAllocatedUnfairLock` + notification macOS locale, intégrés au lanceur et au CLI `roadie timer start|pomodoro|status|cancel`, réglable via `experimental.target_mode.timer_enabled`).
2 661 tests Swift dans 396 suites et 29 tests de scripts réussis.

Session 180, 24 novembre 2026. Spec 162 (Lot 5) — Scratchpad flottant, Dim Inactive et Scènes de travail enrichies :
(1) création de `ScratchpadStore` / `ScratchpadCommandService` (`Sources/RoadieDaemon/ScratchpadService.swift`) : scratchpads flottants nommés persistés localement, centrés sur l'écran actif, protégés contre le retuilage dans `SnapshotService.tilingDecision`, avec repli sur `action.scratchpad`, routage daemon CLI `roadie scratchpad assign|toggle|show|hide|release|list` et commande lanceur `roadie-scratchpad-toggle`, réglable via `tiling.scratchpad_enabled` ;
(2) création de `DimInactiveController` (`Sources/RoadieDaemon/DimInactiveController.swift`, démarré avec le composant bordure de `roadied`) : voiles légers `NSPanel` traversants aux clics au-dessus des fenêtres tuilées visibles inactives de la stage active, événementiel (zéro panneau/timer quand désactivé), réglable via `fx.dim_inactive.enabled` (faux par défaut) et `fx.dim_inactive.opacity` (`0.05...0.75`, défaut `0.22`) ;
(3) enrichissement rétrocompatible de `StageProject` (`extraURLs`, `launchApps`, `displayCount`, `notes`, `launchPlan(runningBundleIDs:)`), CLI `roadie project save [NOM] --url --app --note` et `roadie project info NOM [--json]`, et lancement automatique des apps absentes / ouverture des URLs et dossiers lors de `project open`.
2 673 tests Swift dans 397 suites et 29 tests de scripts réussis.

Session 181, 24 novembre 2026. Spec 163 (Lot 6) — Historique presse-papiers sécurisé & Snippets / Expandeur local :
(1) ajout de `ClipboardConfig`, `SnippetItem` et `SnippetsConfig` (`Sources/RoadieCore/ConfigClipboardSnippets.swift`) validés en TOML et exposés en réglages scalaires + collections éditables (`clipboard.{enabled,max_items,retention_days,excluded_bundles}`, `snippets.{enabled,auto_expand,items}`) ;
(2) création de `ClipboardHistoryService.swift` : filtre de confidentialité strict (`ClipboardSecurityFilter` rejetant `ConcealedType`, `TransientType`, `AutoGeneratedType`, gestionnaires de mots de passe et blocs > 64 Kio), stockage local POSIX atomique `0o600` (`open(O_EXCL|O_NOFOLLOW, 0600)` + `fsync` + `rename` sous `FileLock`), déduplication/épinglage/rétention, et `ClipboardMonitor` (0 timer quand désactivé) ;
(3) création de `SnippetsService.swift` : expansion mono-passe (`{date}`, `{time}`, `{datetime}`, `{clipboard}`, `{cursor}` sans ré-expansion du contenu du presse-papiers), `SnippetTypingBuffer` et `SnippetAutoExpander` (désactivé par défaut, 0 moniteur clavier inactif, ignore toujours `IsSecureEventInputEnabled()`) ;
(4) intégration lanceur (`cb`/`clipboard`, `snip`/`snippet`) et CLI daemon-routée (`roadie clipboard list|search|copy|pin|delete|clear`, `roadie snippet list|expand`).
2 682 tests Swift dans 398 suites et 29 tests de scripts réussis.

Session 182, 25 novembre 2026. Spec 164 (Lot 7) — Layouts avancés : Onglets (`tabbed`) et Ruban défilant (`scrolling`) :
(1) ajout des modes `WindowManagementMode.tabbed` (`tabbed`/`tabs`/`onglets`) et `.scrolling` (`scrolling`/`scroll`/`ribbon`/`niri`/`ruban`) dans `RoadieCore`, avec propriété `allowsWindowOverlapOrOverflow`, et des réglages `tiling.tabbed_bar_height` (`20...44`, défaut `28`) et `tiling.scrolling_column_width` (`0.25...1.0`, défaut `0.65`) exposés dans `SettingsCatalog` ;
(2) création de `TabbedLayoutStrategy.swift` (plein cadre pour 1 fenêtre, barre d'onglets réservée en haut + empilement stable dessous pour 2+ fenêtres) et `ScrollingLayoutStrategy.swift` (colonnes de largeur ratio centrées sur la fenêtre focalisée avec débord cliquable minimal `24 pt` évitant toute collusion avec `HiddenWindowPlacement`) ;
(3) création de `StageTabBarController.swift` (barre d'onglets flottante cliquable avec icônes d'apps, 0 panneau créé hors stage `.tabbed` active à 2+ fenêtres), câblé au cycle de vie `roadied`, menu contextuel NavRail « Mode de disposition », commandes lanceur `roadie-mode-tabbed` / `roadie-mode-scrolling` et CLI `roadie mode tabbed|scrolling` ;
(4) adaptation de `DaemonSnapshot`, `LayoutMaintainer` et `WindowCommands` : préservation de l'ordre persisté et du focus pour `tabbed`/`scrolling`, navigation clavier (`focus` bouclant en `tabbed` et défilant le ruban en `scrolling`, `move` réordonnant durablement `stages.json`), et non-interférence des détecteurs de recouvrement et de réparation de voisines BSP.
2 688 tests Swift dans 399 suites et 29 tests de scripts réussis.

Session 183, 25 novembre 2026. Correctif placement initial des applications lentes à démarrer (ex. iTerm2 + Conda) :
(1) `AXUnresponsiveApps` (`Sources/RoadieAX/SystemSnapshotProvider.swift`) : grâce de démarrage (`startupGraceDuration = 4 s`) enregistrée au `didLaunchApplication` ; un `kAXErrorCannotComplete` rapide (`< 0,25 s`, port AX non encore prêt) applique un backoff court de `0,2 s` au lieu de la quarantaine complète de `5 s` (un vrai timeout lent reste en quarantaine `5 s`) ; `markResponsive` lève la grâce dès la première réponse AX réussie ;
(2) `AXWindowEventObserver` (`Sources/RoadieAX/AXWindowEventObserver.swift`) : réessais d'abonnement accélérés (`[0.25, 0.5, 1, 2, 4] s`) et notification immédiate `AXWindowCreated` lorsqu'un réessai tardif réussit sur une app ayant déjà ouvert une fenêtre ;
(3) `LayoutMaintainer` (`Sources/RoadieDaemon/LayoutMaintainer.swift`) : échéance rapide bornée (`ax_ready_retry`, `[0.15, 0.25, 0.4, 0.6, 1.0, 1.0] s`) dans `deadlines(now:)` tant que `unreadyPlacementWindows` est non vide, évitant d'attendre 2 à 4 s le filet `safety` tout en garantissant zéro boucle au repos.
2 691 tests Swift dans 399 suites et 29 tests de scripts réussis.

Session 184, 25 novembre 2026. Correctif cascade démarrage AX / zoom / mémoire d'échec `failedFrames` (incident iTerm2 `06:25Z`) :
(1) `RoadieAX` (`Sources/RoadieAX/SystemSnapshotProvider.swift`, `AXWindowEventObserver.swift`, `WindowSwitcherWindowAccess.swift`) : mesure de `elapsed` propagée à tous les appels `AXUnresponsiveApps.noteResult` et `AXReadValue.noteEmbeddedErrors` (notamment `focusedWindowID(pid:)` qui déclenchait encore 5 s de quarantaine au lancement), fallback `launchDateProvider` hors verrou si un appel précède `didLaunchApplicationNotification`, suivi `responsivePIDs` et invalidation isolée par PID (`activeLaunchProbes[pid]`) lors de `forget(pid)` à la fermeture ;
(2) `LayoutMaintainer` (`Sources/RoadieDaemon/LayoutMaintainer.swift`) : `fullscreenSiblingHideCommands` diffère le masquage d'une nouvelle fenêtre pendant un zoom de commande lorsque `systemFocusedWindowID == nil` (hors plein écran natif) et arme `ax_ready_retry` via `additionalWaitingWindows` ;
(3) `LayoutMaintainer` (`recordTransition` + `unreadyPlacementScopes`) : mémorisation `preAXFailedTransitionWindows` pour les échecs de transitions animées survenus avant toute écriture AX (`writtenFrames.entry == nil`), et purge de `writeCounts` / `failedFrames` / `expiredFailures` / `failedRestorations` dès la disponibilité AX (que la fenêtre soit passée par `unreadyPlacementWindows` ou réponde dès la première passe), en préservant SPEC-086 et SPEC-029.
2 695 tests Swift dans 399 suites et 29 tests de scripts réussis. Revue indépendante Bridget R3 approuvée.

Session 185, 25 novembre 2026. Mise à jour complète de la documentation FR/EN, captures synthétiques privacy-friendly et propre Git/disque :
(1) `Tests/RoadieDaemonTests/Spec124DocScreenshotsTests.swift` : ajout de 4 nouvelles captures synthétiques bilingues FR/EN sans aucune donnée privée (`launcher-tools.png`, `launcher-clipboard.png`, `launcher-snippets.png`, `layouts-advanced.png`) générées par le moteur AppKit natif de Roadie ;
(2) `README.md`, `README.fr.md` et l'ensemble des guides `docs/{en,fr}/{README,launcher,window-switcher,cli,configuration-rules,features,use-cases}.md` + `examples/roadies.toml` : actualisation additive couvrant les Specs 157–164 (layouts `tabbed`/`scrolling`, scratchpad flottant, Dim Inactive, scènes projet enrichies, convertisseur/pipette/émojis/minuteur-Pomodoro, presse-papiers sécurisé `0o600`, snippets locaux, touches directes `W/Q/M/H/S/A/D` du sélecteur, icônes cliquables du NavRail, perfs et démarrage AX) ; suppression des deux chemins personnels `/Users/moi/.local/bin/roadie` dans `docs/{en,fr}/window-switcher.md` ;
(3) Validation complète : `2 697` tests Swift (`399` suites) + `29` tests Python OK, `roadie config validate --config examples/roadies.toml` OK, `0` lien Markdown cassé, `0` chemin personnel, revue indépendante Bridget R2 approuvée ; nettoyage worktree/branche/caches et `git gc`.

Session 186, 25 novembre 2026. Spec 165 — Tuiles à onglets intégrées dans `spatialBsp` (Tabbed BSP) :
(1) `RoadieTiler` (`BSPTree.swift`, `SpatialBSPLayoutStrategy.swift`, `BSPDivider.swift`, `BSPNativeResize.swift`) et `StageProjects.swift` : ajout de `BSPTree.tabGroup(windowIDs:active:)` rétrocompatible `Codable` avec normalisation stricte (repli auto `2 → 1` vers `.leaf`, sélection d'onglet adjacent sur retrait/projection), placement avec réserve de barre d'onglets `tabBarHeight + 4 pt` (`place(tabBarHeight:)`, `tabBarFrames(...)`, `SizedTree`), opérations pures (`stacking`, `unstacking`, `selectingTab`, `cyclingTab`, `reorderingTab`, `activeWindowIDs`), prise en compte de `tabBarHeight` dans `BSPNativeResize` (conversion bord contenu → bord tuile sur `.up`), `adjustingFence`, `BSPDivider.movingDivider`, et programmation dynamique ascendante par intervalles Pareto-élagués dans `correctingForMinimumSize` ;
(2) `RoadieDaemon` (`DaemonSnapshot.swift`, `WindowCommands.swift`, `LayoutMaintainer.swift`, `DividerResizeRuntime.swift`, `NativeResizeRuntime.swift`) : synchronisation de l'onglet actif en réconciliation et au focus, minimums confirmés partagés entre placement, barres d'onglets et `CommandTreeGeometry`, navigation directionnelle `focus` sautant toujours sur l'onglet actif de la tuile voisine, et commandes `tabCycle` / `tabStack` / `tabUnstack` / `tabMove` / `tabReorder` ;
(3) `StageTabBarController.swift` & `DropPreviewController.swift` : multi-barres simultanées par tuile `.tabGroup` (`barID`) coexistant avec le mode `.tabbed`, clic de focus, glisser horizontal de réordonnancement, glisser-sortir d'un onglet vers `DropPreviewController` pour le détacher en tuile BSP, et empilement intuitif `.stackTab` par maintien de `⌥ Option` au centre ou dépôt direct sur une barre d'onglets existante (aperçu turquoise dédié avec bandeau d'onglets et libellés FR/EN + réactivité `.flagsChanged`) ;
(4) CLI (`roadie tab next|prev|stack|unstack|move` routée daemon + complétion shell), lanceur (`roadie-tab-*`), menu contextuel barre de titre (« Onglets (tuile BSP) ») et documentation FR/EN (`README*.md`, `docs/{fr,en}/{cli,features,use-cases}.md`) ;
(5) Validation : `2 713` tests Swift (`9` XCTest + `2 704` Swift Testing dans `400` suites) + `29` tests Python OK, `git diff --check` propre, revue indépendante Bridget R10 **Approuvé** (153 664 cas arithmétiques validés) ; livraison signée `roadied-cert`, redémarrage, santé 5/5 `ok`, nettoyage complet.

Session 187, 25 novembre 2026. Spec 166 — Fluidité 120 Hz & gestes trackpad natifs, raccourcis clavier autonomes, scratchpad au reboot & barre de titre, et distribution 1-clic (hors notarisation Apple) :
(1) **Horloge 120 Hz & ruban `scrolling` fluide** : `EffectAnimator` adapte sa période de rafraîchissement à la fréquence maximale des écrans connectés (`30...120` Hz ProMotion, zéro CPU au repos) ; `FrameTransitionRuntime` accepte une politique ressort dédiée (`scrollingRibbonPolicy`) et optimise les trames intermédiaires de taille constante en position-seule (`preservesSize = true`) ; `WindowCommands.recenterScrollingRibbonIfNeeded` anime le glissement du ruban lorsque `tiling.scrolling_smooth_scroll = true` (défaut) ;
(2) **Gestes trackpad natifs autonomes (sans BetterTouchTool)** : `ScrollingGestureDetector` (machine à états pure déterministe) + `ScrollingTrackpadGestureController` (moniteurs passifs `NSEvent`, 0 polling) pour le balayage horizontal 3/4 doigts et `⌥ Option + molette` en mode `.scrolling` (`tiling.scrolling_trackpad_gestures`, `tiling.scrolling_trackpad_fingers`), ainsi que le balayage vertical 4 doigts haut/bas pour la Vue d'ensemble (`overview.trackpad_gesture = true`, désactivable si un geste BTT est préféré) ;
(3) **Raccourcis clavier 100 % autonomes (BTT/Karabiner préservés)** : `ShortcutPresets` (`standard`, `vim`, `minimal` sans collision interne, compatibles AZERTY/QWERTY grâce aux keycodes matériels `0–9` dans `TargetSearchHotkey.namedKeyCode`), `ShortcutConfigService`, CLI `roadie shortcuts list|presets|apply-preset|add|remove|check` et `roadie config init [--preset ...]`, 3 commandes Lanceur, barre de préréglages 1-clic et migration optionnelle 1-clic depuis BTT dans **Paramètres > Raccourcis** ;
(4) **Scratchpad barre de titre & politique au reboot** : actions `.scratchpadAssign` / `.scratchpadRelease` dans le sous-menu **Fenêtre** du clic droit barre de titre (actives même sur une fenêtre scratchpad `scope == nil`), et réglage `tiling.scratchpad_reboot_policy` (`reattach_or_relaunch` défaut façon Pyprland, `reattach`, `ephemeral` façon i3/Sway) ;
(5) **Distribution 1-clic (hors notarisation Apple)** : `scripts/generate-cask`, `Casks/roadie.rb`, `scripts/install-release.sh` (téléchargement ou `--dmg`, contrôle SHA-256, levée locale de quarantaine, init non-destructive `config.toml`, LaunchAgent, `--dry-run`), `scripts/package-dmg` mis à jour (`ROADIE_CODESIGN_IDENTITY` optionnel + génération `dist/roadie.rb`), `.github/workflows/release.yml` sur tags `v*`, cibles `Makefile` `cask` et `release-artifacts`, documentation FR/EN et `CHANGELOG.md` ;
(6) Validation : `2 724` tests Swift (`9` XCTest + `2 715` Swift Testing dans `401` suites, dont `Spec166FluidityShortcutsTests` et gardes catalogue `335` réglages / `81` plages) + `34` tests Python (`scripts/tests`, dont `test_distribution.py`) + `git diff --check` 100 % verts. Note Bridget : demande de revue `spec166-review-r1-3de24b8b-v3` (`task_id=1cb97db8-f3c1-41fb-9fd5-deff14a910fc`) bloquée par `dispatch_refusal` (`code=provider_quota_exhausted`, `stage=parent_proof`) ; incident signalé au mainteneur Bridget (`bridget-signal-roadie-1cb97db8-20261125`) conformément à la règle permanente, tâche conservée intacte et travail indépendant poursuivi.

Session 188, 25 novembre 2026. Capture native `⌘ Tab` / `⌘ Maj Tab` (`CGEventTap`), synchronisation complète des documentations FR/EN et nettoyage Git/disque :
(1) **Capture native `⌘ Tab` / `⌘ Maj Tab`** (`b979b878`, `Sources/RoadieDaemon/WindowSwitcherHotkeys.swift`, `Tests/RoadieDaemonTests/Spec166FluidityShortcutsTests.swift`) : interception directe de `command+tab` et `command+shift+tab` par `CGEventTap` sur les profils `[[switcher.shortcuts]]` en `trigger_source = "roadie"`, remplaçant le sélecteur système macOS sans dépendre de BetterTouchTool ni d'AltTab (`17/17` tests ciblés verts, build signé `roadied-cert`, santé 5/5 `ok`, validé en production locale sur les 75 raccourcis migrés depuis BTT) ;
(2) **Documentation FR/EN et exemple synchronisés** : mise à jour additive (`README.md`, `README.fr.md`, `docs/{fr,en}/{README,window-switcher,overview,configuration-rules,use-cases}.md`, `examples/roadies.toml`, `CHANGELOG.md`) couvrant la Spec 166 et la capture native `⌘ Tab`, validée par `roadie config validate --config examples/roadies.toml`, contrôle des liens Markdown relatifs, zéro chemin personnel et tests Python `scripts/tests` ;
(3) **Propreté Git et disque** : branche `main` alignée sur `origin/main`, suppression du répertoire `.worktrees` vide, compactage `git gc --prune=now` et préservation stricte des éléments non intégrés ou de référence (`.roadies/maquettes`, `audits/`, sauvegardes `~/.roadies/backups/`, binaires installés signés `roadied-cert`).

Session 189, 25 novembre 2026. Spec 167 — Étanchéité `scrolling` multi-écrans, premier placement pré-AX des apps lentes & onglets universels par slot (`scrolling`, `masterStack`, `bsp`) :
(1) **Étanchéité `scrolling` multi-écrans** (`ScrollingLayoutStrategy.swift`, `LayoutTypes.swift`, `DaemonSnapshot.swift`, `LayoutMaintainer.swift`, `WindowCommands.swift`, `main.swift`) : détection des jointures horizontales (`scrollingClipEdges`), préservation de la topologie complète (`allDisplays` + repli `cachedGestureSnapshot`) même lors des passes filtrées de `LayoutMaintainer.plannedCommands`, bornage strict des colonnes côté jointure sans débordement ni aspiration sur l'écran voisin, et butée en bout de ruban (`allowCrossDisplay: false`) pour les gestes trackpad / `⌥ + scroll` ;
(2) **Premier placement pré-AX apps lentes** (`LayoutMaintainer.swift`) : `schedulePreAXPlacementRetry` sur échec pré-AX direct ou animé (`writtenFrames.entry == nil`), extension de `unreadyPlacementScopes` aux scopes tuilés non-arbre suivis (`retryTrackedNonTreeScopes`), purge de `failedDriftWindows` au réveil AX et blocage de `reconcileStableVisibleDisplayDrift` tant que le premier placement n'a pas abouti ;
(3) **Onglets universels par tuile / colonne** (`LayoutTabSlots.swift`, `WindowManagementMode.swift`, `StageStore.swift`, `DaemonSnapshot.swift`, `StageCommands.swift`, `WindowCommands.swift`, `StageTabBarController.swift`, `DropPreviewController.swift`, `TitlebarContextMenuController.swift`) : couche pure `LayoutTabSlots` + `PersistentStage.groups` rétrocompatible étendant les piles d'onglets (barres multi-tuiles, `⌥ Option` + dépôt, dépôt sur barre, glisser-sortir, `roadie tab …`, menu clic droit) à `scrolling`, `masterStack` et `bsp` tout en conservant `spatialBsp` intact ;
(4) **Validation & livraison** : `2 732` tests Swift (`9` XCTest + `2 723` Swift Testing dans `402` suites, dont `Spec167UniversalTabsTests`) + `34` tests Python (`scripts/tests`) 100 % verts, zéro avertissement, build Release signé `roadied-cert` installé, daemon redémarré (santé 5/5 `ok`), commit/push sur `main` et purge `.build/` + `git gc`.

Session 190, 25 novembre 2026. Fiabilisation du glisser-déposer `⌥ Option` en onglet (`scrolling` / `drop_preview = "real"`), mise à jour complète des documentations FR/EN et nettoyage Git/disque :
(1) **Glisser-déposer `⌥ Option` & `scrolling`** (`1cf2e208`, `Sources/RoadieDaemon/DropPreviewController.swift`, `Sources/RoadieDaemon/ModifierWindowRuntime.swift`, `Tests/RoadieDaemonTests/Spec167UniversalTabsTests.swift`) : priorité à `.stackTab` lorsque `⌥ Option` est maintenu n'importe où sur la cible (lecture matérielle HID `CGEventSource.flagsState(.combinedSessionState)`), affichage garanti de l'aperçu turquoise « Empiler en onglet » même en mode `fx.drop_preview = "real"`, propagation de `groupMutation` dans `ModifierWindowRuntime`, découpage horizontal 1D sur la portion visible des colonnes `scrolling` (sans `structuralPlacements` 2D parasite) ; `37/37` tests ciblés verts, build signé `roadied-cert`, redémarrage (`pid=84442`, santé 5/5 `ok`) ;
(2) **Documentation FR/EN synchronisée** : mise à jour additive de `README.md`, `README.fr.md`, `docs/{fr,en}/{README,features,use-cases,cli,configuration-rules}.md`, `CHANGELOG.md` et du journal de session pour refléter Spec 167 et le glisser-déposer `⌥ Option` ;
(3) **Propreté Git & disque** : vérification des liens Markdown, zéro chemin personnel, `git diff --check`, commit & push sur `main`, purge des caches temporaires et compactage `git gc`.

Session 191, 26 novembre 2026. Comparatif factuel FR/EN face aux window managers, lanceurs et sélecteurs macOS :
(1) création de `docs/fr/comparison.md` et `docs/en/comparison.md` (tableaux vérifiés face à AeroSpace, yabai, OmniWM, Rift, Amethyst, Raycast, Alfred et AltTab, positionnement suite unifiée vs stack multi-outils, section honnête « Quand choisir un autre outil » et limites assumées de Roadie) ;
(2) intégration d'un tableau synthétique dans `README.md` et `README.fr.md` et référencement dans `docs/{en,fr}/README.md` ;
(3) contrôle complet des liens relatifs Markdown, zéro chemin personnel, `git diff --check`, tests Python `scripts/tests`, commit & push sur `main`.

Session 192, 26 novembre 2026. Specs 168 à 171 — Modules activables à coût zéro (Saut dialogues Ouvrir/Enregistrer, Repli OCR local Vision mesuré, Profils d'écrans + Export/Import portable, Tableau de bord Modules & Onboarding) :
(1) **Spec 168 (`FileDialogJumpService.swift`)** : interrupteur `experimental.target_mode.file_dialog_jump` (défaut `true`, zéro polling), détection ponctuelle `AXSheet`/`NSOpenPanel`/`NSSavePanel` à l'ouverture de la barre, suggestions de dossiers en tête de barre vide, verbe prioritaire `.useInFileDialog` et téléportation via `⌘⇧G` + écriture AX sans modifier le presse-papiers ni perdre le nom du fichier ;
(2) **Spec 169 (`ScreenSearchOCRService.swift`, `AppTargetQueryService.swift`)** : interrupteur `experimental.app_targets.ocr_fallback` (**désactivé par défaut** `false`) + `ocr_fallback_threshold` (`0...30`, défaut `3`), capture ponctuelle ScreenCaptureKit sous garde `CGPreflightScreenCaptureAccess()`, `VNRecognizeTextRequest` `.fast` 100 % local, conversion coordonnées multi-écrans négatifs, déduplication AX et clic sécurisé ; benchmark réel sur ce Mac : `89 ms` / `+200 Mo` RAM à froid (1080p, 1er chargement Vision) et `11 ms` / `+25 Mo` à chaud (1440p), `0 Mo` / `0 ms` tant que désactivé ;
(3) **Spec 170 (`DisplayProfileService.swift`, `PortableConfigService.swift`, `CLICommandRouter.swift`)** : interrupteur `tiling.display_profiles_enabled` (**désactivé par défaut** `false`), signatures topologiques indépendantes des UUID, garde anti-écrasement 60 s, `roadie profile list|save|match|delete` et `roadie config export|import [--dry-run] [--force]` (bundle portable `~`, sans presse-papiers/logs/secrets, validation TOML et backup auto) ;
(4) **Spec 171 (`RoadieModulesCatalog.swift`, `SettingsView.swift`, `LauncherHistory.swift`, `TargetSearchSession.swift`)** : carte centrale « Modules activables » dans `Paramètres > Général` couvrant 15 interrupteurs booléens (tous vérifiés contre `SettingsCatalog` : `340` réglages simples, `82` plages hors rail), parcours clavier `↑`/`↓` dans les 20 dernières saisies du lanceur depuis le haut de la barre (`launcher.history_arrow_navigation`), et checklist `roadie onboarding [--json]` routée au daemon ; documentation FR/EN + `CHANGELOG.md` synchronisés.

Session 193, 26 novembre 2026. Correctifs terrain Modules/OCR/Dialogues, nettoyage disque et refonte vitrine des README FR/EN :
(1) **Persistance des interrupteurs Modules (`19b3d91d`, `SettingsViewModel.swift`)** : `loadVisibleValues()` charge désormais tous les descripteurs de `RoadieModuleCatalog.all` quelle que soit la catégorie active (fin du retour visuel à OFF dans `Paramètres > Général`) ;
(2) **Saut dialogues *Ouvrir/Enregistrer sous* (`19b3d91d`, `FileDialogJumpService.swift`, `TargetModeRuntimeController.swift`, `TargetSearchSession.swift`)** : détection XPC sandboxée (TextEdit via élément focalisé, `AXSheets`, `AXWindows`, boutons `Save`/`Cancel`/`New Folder`), favoris standards `Desktop`/`Downloads`/`Documents`/`Nextcloud`/`Home` en tête et filtrés en #1 dès la saisie, garde anti-écrasement du champ `Save As` avant `⌘⇧G` ;
(3) **OCR local Apple Vision au mot exact (`19b3d91d` + `9d31e83b`, `ScreenSearchOCRService.swift`, `AppTargetQueryService.swift`, `TargetSearchSession.swift`)** : défaut `ocr_fallback_threshold = 0` (complète l'AX sur toutes les fenêtres visibles dès que `ocr_fallback = true`), capture ScreenCaptureKit sans ombres portées (`ignoreShadowsSingleWindow = true`, `scalesToFit = true`, `preservesAspectRatio = false`, `filter.pointPixelScale`), extraction des boîtes mot par mot (`VNRecognizedText.boundingBox(for:)` via `ScreenSearchOCRWordMap`) pour encadrer et cliquer pile sur le mot recherché ;
(4) **Nettoyage & documentation FR/EN** : purge de `~1,40 Go` d'anciens artefacts runtime (`~/.local/state/roadies/validation`, `~/.roadies/diagnostics`, journaux tournés, vieux `.bak`), refonte vitrine compacte de `README.md` et `README.fr.md` (Hero, chiffres mesurés, grille Bento 2 colonnes, tableau vie privée/coût zéro, blocs `<details>` sans perte d'information) et synchronisation complète des guides `docs/{fr,en}/{features,launcher,cli,configuration-rules,comparison}.md` + `CHANGELOG.md`.
(5) **Placement silencieux, règles ponctuelles `rules add-once` & `query stages` enrichi (Spec 172)** : suite aux 4 blocages remontés par le chantier `revue` pour les tests visuels navigateur sans vol de focus, ajout de `--window`, `--display`, `--stage-position` et `--follow|--no-follow` sur `stage assign` / `stage assign-position`, ajout de `--window` / `--follow|--no-follow` / sélecteur indice|UUID|nom et correction `attempted=0 applied=0` sur `window display`, création de `OneShotWindowRulesStore` (`rules add-once|list-once|clear-once` en mémoire, consommation unique + TTL, évaluation immédiate dans `LayoutMaintainer` avec résolution de secours `proc_pidpath` → `.app/Info.plist` pour `--bundle-id` et capture/restitution exacte du focus et de l'écran actif avant lancement via `returnFocusWindowID`/`returnDisplayID`/`lastObservedFocusedWindowID`), et exposition de `position` (`1..N`) + `isActive` dans `AutomationStageSnapshot` (`query state` / `query stages`). Tests unitaires `Spec172SilentPlacementAndQueryTests` (8 tests) verts, daemon installé et vérifié en prod (`e85f2a8a` + `7e43b6a5`), documentation FR/EN et READMEs synchronisés.
(6) **Resize manuel bloqué par faux minimum d'animation** : une image intermédiaire d'animation (`outsideBudget`, `t ≈ 70 %`) relue en retard en sortie de zoom sur Firefox était confirmée comme taille minimale permanente (`treeMinimums`), puis `BSPNativeResize` et `NativeResizeRuntime` appliquaient ce faux minimum à la fenêtre que l'utilisateur était en train de réduire sans le réfuter. Corrigé sur 4 couches (`WrittenFrameRegistry.matchesRecentIntermediate` + rejet dans `confirmRefusalLocked`/`confirmPendingRefusals`, réfutation dynamique sur la source dans `BSPNativeResize.layout`, callback `onObservedSize` dans `NativeResizeRuntime` → `LayoutMaintainer.observeAchievedSize`, et réfutation automatique dans `treeLayoutCommands` dès qu'une taille visible plus petite est observée). 224 tests verts (`Spec142|Spec043|LayoutMaintainer|WrittenFrame`, dont 3 nouveaux tests de régression).
(7) **Vision, lecture, scalpel PNG et attente réactive pour agents IA (Spec 173, Lots 1 & 2)** : ajout de `AgentConfig` (`Sources/RoadieCore/ConfigAgent.swift`, liste noire intégrée non contournable des gestionnaires de mots de passe + `blocked_bundles`, interrupteur `agent.enabled` dans `SettingsCatalog`/`RoadieModulesCatalog` à coût zéro au repos), exécution asynchrone hors `@MainActor` sur `CommandSocketServer.agentQueue` (zéro gel WM, timeout dynamique jusqu'à `130 s`, résolution relative `--out`), `AgentVisionService.swift` (`roadie agent find|read|capture|wait` sur fenêtres actives et stages inactives via AX monocible sans `isCovered` + SCK/Vision `onScreenWindowsOnly: false`, rejet `AXSecureTextField`, gestion multi-occurrences `0|N|union|all` + `otherMatches`, tailles `--pad`/`--pad-x`/`--pad-y`/`--box WxH`/`--rect`), et `roadie window resize [--window ID] --size WxH`. 73 tests ciblés verts (`Spec173|Spec172|Spec171|Spec155|SettingsCatalog|CommandSocket|ScreenSearchOCR`), build Release signé `roadied-cert` installé, vérifié en live sur fenêtres active, inactive et `KeePassXC` (refusé).
(8) **Correctif resize et drag masqués par un calque plein écran de partage d'écran** : `Microsoft Teams ModuleHost` (`Sharing Indicator`, couche `2147483631`, `3840×2160` sur l'écran externe, sans élément AX) masquait toutes les fenêtres sous-jacentes dans `FocusFollowsMousePicker` et `WindowDragReorderController`, empêchant `NativeResizeRuntime` de démarrer et provoquant le retour immédiat des fenêtres redimensionnées. `WindowSnapshot.isPointerPassthrough` étendu aux calques plein écran non interactifs (`!isTileCandidate && role == nil && subrole == nil && furniture == nil && frame == display.frame`), avec test de régression dans `Spec154PointerOcclusionTests` (`75/75` tests verts), installation Release signée `roadied-cert`, commit/push sur `main` et purge `.build/`.
(9) **Correctif recherche à l'écran / OCR Vision tronquée en multi-fenêtres** : `LiveAppTargetProvider.visibleWindows()` scannait aussi toutes les fenêtres parquées sur stages inactives (`x = 5639`), qui saturaient le plafond `TargetSearchModel.maxTargets = 500` avant même que Thunderbird, Teams ou Firefox n'arrivent (`room == 0` -> 100 % des cibles ignorées), tandis que le plafond OCR de `150` lignes tronquait les pages denses 4K (`186` lignes sur Firefox). Corrigé par `isParkedOffDisplays` dans `AppTargetQueryService.swift`, passage de `TargetSearchModel.maxTargets` à `2500`, plafond OCR `350–500`, et déduplication AX/OCR conditionnée à la présence effective du texte dans la cible AX (`ScreenSearchOCRService.swift`). Tests `Spec169ScreenSearchOCRTests` + `TargetSearchModelTests` verts, installation Release signée `roadied-cert`, commit/push sur `main` et purge `.build/`.
(10) **Correctif resize natif masqué par la fenêtre `Window Server` / `Cursor`** : lors d'un partage d'écran ou d'une composition curseur macOS, `Window Server` expose le pointeur lui-même (`id=3`, `Cursor`, `28×40`, couche `2147483630`) à l'index `0` de `snapshot.windows`. Quand un relevé capturait `Cursor` au bord de la fenêtre juste avant le clic, `FocusFollowsMousePicker.gestureTargetWindow` heurtait `Cursor` (`frontIndex == 0`), retournait `nil` et faisait revenir la fenêtre redimensionnée à sa taille initiale. Ajout de `isWindowServerPointerOverlay` dans `WindowDecoration.swift` (`Cursor`, `StatusIndicator`, hors `Menubar`) + test de régression dans `Spec154PointerOcclusionTests`, build Release signé `roadied-cert` installé, commit/push sur `main` et purge `.build/`.
(11) **Généralisation systémique du filtrage d'overlays et rattrapage du resize natif sur clic tenu** : pour éliminer toute la classe d'échecs d'occlusion au lieu d'empiler des cas particuliers par app, ajout rétrocompatible de `cgLayer` (`kCGWindowLayer`) et `cgAlpha` (`kCGWindowAlpha`) sur `WindowSnapshot` (`SystemSnapshotProvider.swift`), filtrage générique dans `WindowDecoration.isPointerPassthrough` (`cgAlpha <= 0.01`, `cgLayer < 0`, et tout calque non-AX à couche extrême `cgLayer >= 1000`, en gardant bloquants les vrais panneaux flottants à couche basse comme `layer = 19`), et rattrapage générique `NativeResizeRuntime.recoverFromPointerResize` + `UserInputActivity.adoptPointerResize` branché sur `kAXWindowResizedNotification` dans `Sources/roadied/main.swift` quand le bouton gauche est physiquement enfoncé (hors drag, poignée `DividerResizeRuntime.isDragging`, ou session déjà confirmée ; sans effet de bord en cas de refus). 3 nouveaux tests de régression (`Spec154PointerOcclusionTests` + `Spec142NativeResizeRuntimeTests`), `80/80` tests ciblés verts dans 12 suites, build Release signé `roadied-cert` installé, commit/push sur `main` et purge `.build/`.

Session 194, 5 décembre 2026. Fiabilisation systémique du placement silencieux (`rules add-once`, `--stage-position`, `[[rules]]` avec `follow = false` et critère `command_regex`) :
(1) **Levée du blocage FIFO dans `OneShotWindowRulesStore` + `LayoutMaintainer`** : suite aux incidents terrain de Sentinelles 3D (une règle `--stage-position 4` différée bloquait pendant 120 s les règles suivantes et décalait la consommation), ajout de `matchingRules(for:now:)` (filtrage hors verrou, Swift 6 `Sendable` propre) et parcours de toutes les règles ponctuelles correspondantes jusqu'à la première applicable ;
(2) **Création automatique de créneau `--stage-position N`** : dans `LayoutMaintainer.applyOneShotRulePlacement`, lorsqu'une position dépasse le nombre de stages visibles/vides de `StagePresentationOrder`, création d'une stage dédiée via `stageIDForMissingPosition` (préfère `Stage N` si libre, sinon prochain ID numérique libre sans jamais mélanger dans une stage à membres fermés) ;
(3) **Protection et restitution de focus unifiées pour `[[rules]]` (`follow = false`)** : factorisation de `preserveFocusForSilentPlacement(...)` partagée entre `applyOneShotRulePlacement` et `applyRulePlacement` (correction au passage de l'ordre suppression/copie `targetScope` dans `applyRulePlacement` et transmission explicite de `focusWindow: destination.follow`) ;
(4) **Critère durable `command_regex` par ligne de commande processus** : ajout de `LiveSystemSnapshotProvider.resolveProcessCommandLine(pid:)` (`KERN_PROCARGS2` borné strictement à `argv[0..<argc]` sans jamais exposer `envp`, cache borné `(pid, startTime)`), câblé dans `RuleMatch`, `ConfigLoaderAndValidation`, `WindowRuleValidator`, `WindowRuleMatcher`, `OneShotWindowRule`, `CLICommandRouter` (`--command-regex` / `--command-line`), `SettingsCollectionCatalog`, `AutomationSnapshotService`, `Formatters` et `WindowRuleAffinityService`, et activation de la règle durable `playwright-chrome-stage4` dans `~/.config/roadies/roadies.toml` ;
(5) **Validation** : `338/338` tests ciblés verts dans 48 suites (dont 5 nouveaux tests de non-régression dans `Spec172SilentPlacementAndQueryTests`), build Release signé `roadied-cert` installé, daemon redémarré et vérifié, commit/push sur `main` et purge `.build/`.
(6) **Passe `N+1` suite à la porte des 3 questions** : élargissement de `playwright-chrome-stage4` dans `~/.config/roadies/roadies.toml` à `--remote-debugging-(pipe|port)`, `--user-data-dir=(/tmp/|/private/tmp/|/var/folders/)` et `Google Chrome for Testing` ; factorisation de `StagePresentationOrder.stageIDForMissingPosition` + option `--create` et message explicite sur `roadie stage assign-position` ; colonnes `POS` et `LIVE` ajoutées à `roadie stage list` sans casser les 5 colonnes d'origine ; et masquage gardé des popups secondaires non tuilables (`scope == nil`, ex. « Translate this page? ») des PID dont 100 % des fenêtres gérées sont sur une stage inactive (`LayoutMaintainer.hideInactiveStageCommands`, avec préservation stricte du focus, PiP, scratchpad, exclusions/flottants et processus système). 3 nouveaux tests de régression dans `Spec172SilentPlacementAndQueryTests`, build Release signé `roadied-cert` installé et vérifié en direct.

Session 195, 16 décembre 2026. Allègement, réactivité et résilience du daemon sous forte charge (Spec 174) :
(1) **Filtrage du bruit AX et des sélections de texte** (`AXWindowEventObserver.swift`, `FocusFollowsMouseController.swift`, `Sources/roadied/main.swift`) : ignore `AXUIElementDestroyed` sans `windowID` (39 % des `live_tick` mesurés sur 5 jours) et ne lance plus de relevé AX complet ni de tick `drag` pour les glisser-déposer de contenu hors barre de titre (64 pt), bordures (12 pt) ou événement AX de géométrie (22 % des `live_tick`) ;
(2) **Journal `EventLog` asynchrone regroupé** (`EventLog.swift`, `Sources/roadied/main.swift`) : ajout de `EventLogBatchWriter` hors `@MainActor` (lots jusqu'à 32 lignes ou 100 ms, flush synchrone garanti sur `tail(limit:)` et dans `ShutdownRegistry` avant libération du verrou daemon) ;
(3) **Quarantaine AX progressive et timeout passif réduit** (`SystemSnapshotProvider.swift`) : `AXMessaging.observationTimeout = 0.25 s` pour les lectures d'observation (contre `0.5 s` pour les écritures) et backoff progressif `5 s -> 15 s -> 30 s` sur timeouts consécutifs dans `AXUnresponsiveApps` (réinitialisé dès la première réponse réussie) ;
(4) **Redémarrage propre sans déversement des stages inactives** (`RestoreSafetyService.swift`, `Sources/roadied/main.swift`) : `startRun(skipManagedInactiveStages: true)` ne récupère que les fenêtres orphelines au démarrage de `roadied` tout en gardant la restauration complète `unhideAll` pour `restore-watch` après arrêt/crash ;
(5) **Vignettes GPU allégées et ScreenCaptureKit borné** (`RailThumbnailStore.swift`, `RailController.swift`, `OverviewController.swift`) : rafraîchissement à `60 s` pour les fenêtres parquées déjà en cache, `purgeDetailedCache()` immédiate à la fermeture de la Vue d'ensemble, et wrappers bornés à `4 s` à reprise unique (`shareableContentBounded`, `captureImageBounded`) éliminant les fuites `SWIFT TASK CONTINUATION MISUSE` et verrous `inFlight`/`sceneCaptureBusy` figés ;
(6) **Validation & livraison** : 5 nouveaux tests dans `Spec174PerformanceAndResilienceTests`, mise à jour du garde-fou `Spec155ConfigGuardTests` (`commandRegex`), suite complète Swift (`2 782` tests dans `409` suites) + Python (`scripts/tests`) 100 % verte, build Release signé `roadied-cert` installé, daemon redémarré et vérifié, commit/push sur `main` et purge `.build/` + `git gc`.
(7) **Passe 2 guidée par profilage live (`sample`, `footprint`, `CGWindowList`)** : déport de `looksBlank` et `detachedSRGBBitmapCopy()` hors `@MainActor` + `retainDetailed: false` pour le rail (`RailThumbnailStore.swift`, `RailController.swift`) ; cache `stat` mémoire sur `RailRuntimeStateStore.load()` et `OuterGapsContext` résolu une fois par passe dans `SnapshotService.reconcileTrees` (`RailRuntimeState.swift`, `DaemonSnapshot.swift`) ; libération `setFrame(.zero)` à la fermeture sur `DropPreviewOverlayWindow`, `OverviewPanel` et `ZoneThumbnails`, et refonte de `BorderPanel` en 4 bandes périmétriques non chevauchantes (`BorderStripLayout`, ~`45 Mo` ramenés à ~`1,2 Mo` de tampon Retina, même tracé arrondi au pixel près) ; `RestoreSafetyRuntimeController` branché sur `roadieSnapshotDidPublish` + battement `30 s` toléré, `DaemonStatusPublisher` asynchrone hors `@MainActor`, suppression de l'injection `drag` dans `TickScheduler.buttonsReleased(gestureEnded: false)`, et `timer.tolerance` sur les timers de fond. 4 nouveaux tests ajoutés dans `Spec174PerformanceAndResilienceTests`, suite complète Swift + build Release signé `roadied-cert` + vérification live + purge `.build/`.
(8) **Passe 3 guidée par `heap` et `sample`** : plafond `LauncherRecentFiles.maxCachedEntries = 2_000` dans `LauncherFiles.swift` (évite de retenir ~`35 Mo` de `CFString` pour des dizaines de milliers de fichiers sur 10 ans, Spotlight complet conservé) ; `DividerResizeRuntime` passé en événementiel sur `roadieSnapshotDidPublish`/`roadieWindowFramesDidRepublish` en mode monolithique (zéro timer `0,15 s` au repos) ; filtrage de `BorderController.handlePointerEvent` sur `couldAffectWindowGeometry` pour ignorer sélections de texte et clics simples ; et lecture CoreFoundation directe (`CFArray`/`CFDictionary`, zéro pontage `[[String: Any]]`) dans `LiveSystemSnapshotProvider` (`existingWindowPIDs`, `windows`, `lightweightWindows`) en gardant strictement `optionOnScreenOnly` pour l'ordre Z compositeur. Nouveau test dans `Spec174PerformanceAndResilienceTests`, suite complète Swift, build Release signé `roadied-cert`, mesures live avant/après et purge `.build/`.

## Session 175 du 16 décembre 2026 - Décisions de placement et restauration

Deux reproductions sur la révision de départ ont montré une restauration vers un autre propriétaire et une attribution d'actions à plusieurs règles. La restauration vérifie maintenant l'identité, y compris lors de la reprise hors écran. Le moteur et la commande d'explication utilisent la même décision. Le dernier résultat de placement est consultable en mémoire, avec cause et relecture si disponibles.

Le sélecteur conserve les éléments si une exclusion échoue et distingue recherche, filtre et liste vide. Le journal filtre les titres, limite ses droits et permet un partage expurgé. Le suivi des commandes sépare attente et traitement. L'installation depuis Git vérifie la révision avant et après compilation. Les contrats et limites figurent dans la décision 033 et dans le dossier de spécification 175. Contrôles sur doublures, rendu AppKit hors écran, suite Swift en série et tests des scripts. Les preuves locales d'activation restent hors du dépôt.

## Session 176 du 29 décembre 2026 - Plein écran et glisser depuis le rail

Le sélecteur conserve une référence aux pleins écrans observés, vérifie le processus et le numéro de fenêtre et contrôle que la fenêtre sélectionnée est visible au premier plan. Le retour au plein écran ne modifie ni les stages ni les cadres. Le rail reprend ce contrôle lorsque le processus propriétaire est connu. En cas d'échec, le sélecteur indique qu'il n'a pas pu afficher la fenêtre.

Le glisser depuis une icône sous la vignette reprend la fenêtre du clic. Les autres fenêtres de la même application restent en place. Les contrôles couvrent les vues empilée, en perspective et en mosaïque. Le rendu de la carte au repos est inchangé. Le cas Netflix dans Brave reste à confirmer en utilisation réelle.

## Session 177 du 29 décembre 2026 - Architecture haute charge en quatre paliers

Pour maintenir la réactivité de Roadie quand le Mac est saturé en CPU, quatre paliers complémentaires ont été intégrés et validés :

1. **Priorité OS, anti-spirale et congestion automatique (Palier 1)** : LaunchAgent configuré en `ProcessType = Interactive` et `Nice = -5` (`scripts/install`, `scripts/install-release.sh`) avec activité `beginActivity([.userInitiatedAllowingIdleSystemSleep, .latencyCritical])` ; `producerObservationMaxAge = 2 s` et reprise anti-spirale `allowConcurrentObservationChange` dans `LayoutMaintainer.prepareTick()` (tout en conservant le contrat de fraîcheur `Spec149ReviewTests` au premier essai) ; `AXMessaging.observationTimeout` (`0,25 s`) sur les fenêtres enfants, le bouton plein écran et `focusedWindowID` avec `AXUnresponsiveApps.slowCallThreshold = 0,18 s` ; réutilisation du focus système brut relevé hors `@MainActor` lors des passes préparées ; et `SystemCongestionMonitor` (observation `>= 150 ms`, écriture AX `>= 80 ms` ou charge CPU `>= 1,5x` cœurs).
2. **Fil dédié `CGEventTap` (Palier 2)** : `DedicatedEventTapThread` (fil `.userInteractive` + `CFRunLoop`) héberge désormais les trois taps permanents (`WindowSwitcherHotkeyRegistry`, `ModifierWindowGestureController`, `WindowDragReorderController`) avec pré-filtrage sous `OSAllocatedUnfairLock` sans passage `@MainActor` sur les frappes et mouvements courants.
3. **`StageStore` en mémoire et chemins hors `@MainActor` (Palier 3)** : `StageStoreMemoryRuntime` (lecture/mutation RAM + écriture disque asynchrone coalescée à `50 ms` + flush synchrone à l'arrêt) activé dans `roadied` (`run` et `tiler`), activation plein écran / autre bureau du sélecteur déportée en `Task.detached`, requêtes lecture seule `roadie query ...` routées sur `CommandSocketServer.agentQueue`, et mode congestionné de `FrameTransitionRuntime` en un seul lot final asynchrone par PID (annulable par génération, sans trame intermédiaire 120 Hz ni capture de scène).
4. **Observation dirty-PID et priorité aux fenêtres entrantes (Palier 4)** : réutilisation de `AXAttributeCache` (`volatileTTL = 60 s`) avant `AXApplicationWindows(pid:)` pour éviter les IPC AX sur les processus d'arrière-plan inchangés, et exécution des fenêtres visibles entrantes avant les masquages dans `FrameTransitionRuntime` et `SnapshotService.apply`.

Validation : 6 tests dédiés dans `Spec177HighLoadArchitectureTests`, suite complète Swift (`2 810` tests dans `410` suites + `9` XCTest) et `34` tests Python (`scripts/tests`) verts, build Release signé `roadied-cert` installé, redémarré et vérifié en live.

## Session 178 du 29 décembre 2026 - Ultra-réactivité (stages, fenêtres, NavRail et sélecteur) et annulation ⌘Échap

Après l'ajout de l'annulation du sélecteur par `⌘Échap` (fil dédié `CGEventTap` + variantes Carbon + `WindowSwitcherController.handleEscape()`), quatre axes d'accélération directe ont été intégrés :

1. **Bascules de stages (Axe A)** : ajout du profil `snappy` (`80 ms`) et de `[fx.animations].stage_scene = false` par défaut (bascule directe asynchrone sans double capture ScreenCaptureKit de `90 à 220 ms`, réactivable dans Paramètres > Effets), suppression du second relevé AX redondant dans `StageCommands.switchDisplay` (`SnapshotService.reconciledSnapshot(reusing:)`), et focus AX asynchrone annulable par génération.
2. **Commandes fenêtres et placements hors animation (Axe B)** : `SnapshotService.fastCommandSnapshot()` sur les commandes chaudes (`StageCommands`, `WindowCommands`, `LayoutCommandService`) et `FrameTransitionRuntime.scheduleImmediateAsync` pour déporter même les placements sans animation sur `InteractiveFrameDispatcher` par PID.
3. **NavRail (Axe C)** : cache mémoire `(chemin, mtime)` de `RailVisualConfig`, surbrillance optimiste immédiate au clic (`RailPanel.setActiveStageOptimistic`), et cadence du timer actif de survol/auto-hide ramenée de `80 ms` à `16 ms` (zéro timer au repos).
4. **Sélecteur `⌘Tab` (Axe D)** : présentation immédiate à `t = 0 ms` depuis `provisionalLoad()`, réutilisation du `WindowSwitcherPanel` et de `SharedAppIconCache`, et libération immédiate de la session UI avec activation AX asynchrone pour toutes les fenêtres.
