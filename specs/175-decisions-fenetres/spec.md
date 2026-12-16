# Session 175 - Des décisions de placement vérifiables

Demande initiale du 16 décembre 2026, « fait tout », à la suite de la revue de Roadie du même jour. Le dossier 155 indiqué par l'ancien pointeur concerne la consolidation précédente.

## Demande reformulée

Corriger les quatre défauts, rendre les déplacements explicables, protéger les journaux, mesurer le coût des commandes et fiabiliser l’installation. Conserver un seul service macOS et la priorité actuelle des règles. Une fenêtre dont le propriétaire a changé doit rester en place. Distinguer une décision, une tentative et le résultat observé, y compris en cas d'échec. Le propriétaire désigne l'application et, quand on le connaît, le processus d'origine.

## Scénarios et critères de réception

### US1 - Restaurer la bonne fenêtre (P1)

FR01. Lors d’une restauration ou d'une récupération après disparition d'écran, ignorer toute ancienne position incompatible avec le propriétaire actuel. Signaler les fenêtres manquantes. Garder les anciennes sauvegardes lisibles et restaurer le cas légitime. Une identité ambiguë ne justifie aucun déplacement de restauration manuelle.

### US2 - Comprendre une règle et un déplacement (P1)

FR02. Une seule règle gagnante, même avec plusieurs correspondances. Respecter l'arrêt, expliquer les autres résultats sans leur attribuer les actions. Garder un diagnostic lisible par les scripts.
FR03. Pour une fenêtre donnée, restituer la dernière tentative connue, son déclencheur, la règle connue, la position visée, le retour observé et la nouvelle tentative éventuelle. Distinguer l'indisponibilité, la mise à l'écart et une cause inconnue. Refuser toute attribution à un autre propriétaire. Distinguer état actuel et historique.

### US3 - Utiliser le sélecteur (P1)

FR04. Pour cartes et zones, confirmation avant retrait. Un doublon confirmé est sans danger. En cas de refus, conserver les éléments et proposer de réessayer.
FR05. Distinguer chargement, liste vide, recherche infructueuse, filtre de portée et liste disponible. Conserver le clavier et l'accessibilité.

### US4 - Diagnostiquer en confiance (P2)

FR06. Aucune valeur de titre de fenêtre dans les nouveaux événements ordinaires. Restreindre les droits des journaux actifs et tournés au propriétaire, offrir une sortie de partage expurgée, y compris pour les anciennes entrées.
FR07. Distinguer les deux inventaires de fenêtres dans l'aide et la documentation. Mesurer attente et traitement sur le fil de l'interface, notamment au rechargement. Conserver l'état précédent en cas d'erreur.
FR08. Identifier la révision installée depuis des sources propres et vérifier la concordance du service démarré. Aucune modification du mode de signature ni lancement automatique de CI.

## Réussite mesurable

Les deux reproductions de la revue et les cas de refus, doublon, changement d'écran, disparition, reprise, filtre et confidentialité passent. Le diagnostic ne confond jamais règle sélectionnée et effet observé dans les essais. Sur l'installation locale, les cinq contrôles passent et la révision installée correspond à la branche principale distante. Conserver les preuves sans donnée brute privée.

## Dépendances et limites

Sessions 002 (règles), 017 (placement), 056 et 137 (sélecteur), 125 (explication), 155 (distribution) et 174 (performances). Aucun nouveau compte, envoi réseau, changement de modèle de priorité ou publication de version publique.
