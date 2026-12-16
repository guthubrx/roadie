# 033 - Expliquer les déplacements à partir du résultat observé

Décision retenue le 16 décembre 2026.

## Contexte

Un numéro de fenêtre peut être réutilisé. Le diagnostic et la mise en œuvre choisissaient les règles séparément. Un échec avant la première écriture ne laissait aucune trace permettant de distinguer une fenêtre absente d'une application mise à l'écart.

## Décision

Conserver le service macOS unique. Partager le choix pur de la première règle entre le moteur et la commande de diagnostic. Conserver l'ordre des priorités et les arrêts. L'état du bloc-notes ne change que lors de l'exécution.

Vérifier l'application et, si connu, le processus du propriétaire avant de réutiliser une position. En cas d'ambiguïté, ignorer cette ligne lors d'une restauration manuelle. Le secours d'une fenêtre actuellement hors écran reste possible, sans reprendre la position d'un autre propriétaire.

Conserver dans le registre des écritures le dernier résultat observé par numéro de fenêtre, avec son propriétaire. Écarter les images intermédiaires et les opérations annulées. Seule la relecture d'un cadre permet de décrire le résultat. La commande d'explication distingue la politique actuelle de cette observation passée.

## Conséquences

La mémoire conserve au plus 512 résultats, sans titre de fenêtre. Après un redémarrage ou une éviction, l'explication signale l'absence de preuve. Le compteur regroupe les échecs suivis d'un nouvel essai du même propriétaire vers la même position dans les dix secondes, pour une même génération ou une reprise explicite. Une ancienne sauvegarde sans processus exige une correspondance supplémentaire du nom et du titre. Les anciens membres de stage sans processus ne stockent que l'identifiant d'application et le titre. Les deux doivent concorder. Un changement de titre peut donc empêcher cette restauration. Deux exécutions avec des valeurs identiques restent indiscernables. Une réutilisation au sein du même processus avec le même numéro reste indiscernable.

Les événements usuels omettent les champs de titre. Le partage restitue uniquement l'heure et une catégorie autorisée. Les sauvegardes de restauration et les anciens journaux restent privés. Aucune mesure ne déclenche de déplacement supplémentaire.
