# Plan de livraison 175

Swift 6, macOS 14+, SwiftPM et AppKit. Aucune nouvelle dépendance. Préserver le service unique et les deux schémas de sortie. Tests ciblés sur doublures avant modification, puis suite sérielle et activation locale signée. Aucun coût permanent de capture ou de sondage.

1. US1. Valider le couple numéro et propriétaire dans RestoreSafetyService avant de récupérer un cadre. Réutiliser la vérification pour les membres hors écran. Ne pas empêcher le secours des fenêtres réellement cachées.
2. US2. Sortir la décision pure du routeur et du service de commande en utilisant WindowRuleMatcher, le moteur existant et RuleEvaluation. Séparer lecture, décision, écriture et observation du résultat. Conserver une trace bornée dans WrittenFrameRegistry au point commun ApplyPlan, avec origine, génération et identité. Utiliser window explain, sans titre dans le journal.
3. US3. Distinguer refus et présence dans SwitcherExclusions. Retirer les zones et la carte seulement après confirmation. Employer le panneau existant pour l'erreur et les différents états vides.
4. US4. Filtrer les deux formats d'événements avant écriture dans EventLog, restreindre les droits et n'exporter que des métadonnées autorisées. Mesurer attente et exécution depuis CommandSocketServer dans les outils de performance existants. Expliquer les inventaires et contrôler la révision avant et après installation.
5. Tests Swift et scripts, vérification des contrats, audit de la révision, intégration et vérification sur le service. Conserver les preuves hors Git.

Constitution. Le pointeur de session 155 était ancien. La branche de session, la demande explicite et la dernière session 174 du journal déterminent le nouveau dossier. Les chemins de preuve restent locaux.
