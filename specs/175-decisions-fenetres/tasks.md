# Session 175 - Tâches

## US1 - Restauration (P1)
- [x] T001 [US1] Rejouer les deux témoins négatifs de la revue dans Tests/RoadieDaemonTests/{RestoreSafetyServiceTests,RulesCommandTests}.swift et constater le défaut avant correction (FR01, FR02).
- [x] T002 [US1] Filtrer les cadres, sauvegardes et reprises dans Sources/RoadieDaemon/RestoreSafetyService.swift. Tester propriétaire, disparition, ancien format et écran retiré (FR01).

## US2 - Décisions et diagnostic (P1)
- [x] T003 [US2] Unifier le choix des règles dans Sources/RoadieDaemon/{WindowRuleMatcher,WindowRuleEngine,RulesCommandService,Formatters}.swift. Tester ordre et arrêt (FR02).
- [x] T004 [US2] Relier origine, règle, propriétaire, essai et retour dans Sources/{RoadieAX/WrittenFrameRegistry,RoadieDaemon/DaemonSnapshot,RoadieDaemon/LayoutMaintainer}.swift et les essais de placement. Vérifier les changements de génération (FR03).
- [x] T005 [US2] Expliquer le dernier mouvement dans Sources/RoadieDaemon/CLICommandRouter.swift. Tester l'absence de preuve et l'issue de reprise (FR03).

## US3 - Sélecteur (P1)
- [x] T006 [US3] Protéger les deux exclusions dans Sources/RoadieDaemon/{SwitcherExclusions,WindowSwitcherController}.swift et Tests/RoadieDaemonTests/Spec137CardIconsTests.swift. Vérifier doublon, succès et refus (FR04).
- [x] T007 [US3] Vérifier les messages de recherche, filtre et chargement du panneau Sources/RoadieDaemon/WindowSwitcherPanel.swift, dont son rendu natif (FR05).

## US4 - Exploitation (P2)
- [x] T008 [US4] Durcir Sources/RoadieDaemon/EventLog.swift et la sortie events tail dans CLICommandRouter.swift. Tester les deux formats, les rotations et le partage (FR06).
- [x] T009 [US4] Mesurer attente et traitement dans Sources/RoadieDaemon/{CommandSocketServer,PerformanceLogService}.swift. Documenter les inventaires et la confidentialité dans README.fr.md et README.md, tester la sortie (FR07).
- [x] T010 [US4] Rendre la provenance de scripts/install vérifiable sur un arbre propre et tester les refus dans scripts/tests/test_lifecycle.py (FR08).
- [x] T011 [US4] Contrôler les scénarios combinés, exécuter scripts/test en série et scripts/tests, documenter décision et journal dans docs/decisions et .specify/memory/sessions/journal.md (FR01 à FR08).
