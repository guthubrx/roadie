# Audit de réutilisation 175

## Decision
Statut: PASS

Le service, le stockage, les diagnostics et le panneau existent. Les ajouts portent sur les contrats de décision et leurs tests.

## Synthèse
Huit besoins, huit points de réutilisation, aucune dépendance nouvelle.

## Réutilisations correctement identifiées
| Besoin | Existant et preuve | Décision |
|---|---|---|
| FR01 | RestoreSafetyService.swift:449, 207 et 242 | Filtrer les propriétaires en amont et au secours |
| FR02 | WindowRuleMatcher.swift:86, WindowRuleEngine.swift:74 et RulesCommandService.swift:49 | Un parcours de décision |
| FR03 | WrittenFrameRegistry.swift:45, DaemonSnapshot.swift:2406, CLICommandRouter.swift:1748 | Associer résultat et propriétaire à la dernière tentative |
| FR04 | SwitcherExclusions.swift:10 et WindowSwitcherController.swift:684 | Vérifier le résultat avant effet |
| FR05 | WindowSwitcherPanel.swift:555, WindowSwitcherController.swift:518 | Réutiliser le statut et les filtres |
| FR06 | EventLog.swift:256, 262, 295 et CLICommandRouter.swift:757 | Filtrer à la source, partager par liste blanche |
| FR07 | CommandSocketServer.swift:180, PerformanceLogService.swift:44 et CLICommandRouter.swift:389 | Mesurer sans contenu de commande |
| FR08 | scripts/install:101 et DaemonHealth.swift:338 | Vérifier le même identifiant |

## Existant potentiellement pertinent non mentionné
La quarantaine existe dans AXUnresponsiveApps. Ne pas en créer une autre. Le panneau a un message et une recherche. Aucun nouvel écran.

## Duplications évidentes
Aucune ajoutée. Remplacer la double évaluation des règles.

## Mémoires et règles applicables
AGENTS.md, constitution, standards, journal et décisions 007, 008, 009 et 025. Tests sériels, signature locale inchangée et preuves hors dépôt.

## Specs livrées applicables
002, 017, 056, 125, 137, 155 et journal 174.

## Journal de recherche
Recherches par responsabilité et symbole avec rg dans Sources, Tests et scripts. Inspection des points d'entrée et des usages de restore, apply, firstMatch, actionsApplied, ban, tail, performance, build_commit et du manifeste Swift.

## Arbitrages
Étendre les structures et tests en place. Le registre brut ne permet pas de déduire le propriétaire, le déclencheur et l'issue. Ajouter une valeur métier bornée, sans second service.

Le registre garde ses compteurs d'écriture. PlacementObservation mémorise à part le dernier résultat final pour une fenêtre identifiée, y compris si aucun élément accessible ne permet de commencer l'écriture. Le service d'explication et les événements de la disposition lisent cette même observation. Les catégories d'échec réutilisent la quarantaine existante.

Le résultat local de SwitcherExclusions distingue une présence confirmée d'une écriture refusée. La transaction des paramètres vérifie que la collection initiale est toujours à jour. EventLog utilise le même contrôle du descripteur pour les fichiers existants et à chaque ouverture en écriture. Le partage utilise le catalogue des événements. Le serveur mesure la commande à l'entrée de la file existante. Aucun ordonnanceur supplémentaire.

Après contre-revue, la mutation contrôlée de ZoneHistory fournit déjà une valeur facultative. Propager cet échec jusqu'au panneau permet de conserver les images. Les refus utilisent le libellé et le mécanisme de reprise des actions existants.

## Gate avant tasks
- [x] Aucune duplication évidente non arbitrée
- [x] Chaque item du plan a une ligne d'audit
- [x] Règles projet lues
- [x] Specs proches vérifiées
- [x] Le plan prévoit la réutilisation
