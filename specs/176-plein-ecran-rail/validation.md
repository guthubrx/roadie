# Vérifications

Les événements du 29 décembre indiquent dix échecs concernant une même fenêtre de Brave. L'ouverture de l'application a été demandée. Aucune des dix tentatives n'a confirmé la fenêtre. Les journaux ne permettent pas d'attribuer l'échec au site ou à Brave.

## Reproduction et contrôle

- Le test de deux fenêtres de même géométrie a reproduit la sélection de la mauvaise fenêtre. Le contrôle par identifiant interdit ce repli pendant un changement d'espace.
- La simulation du retour au plein écran a reproduit une tentative de redimensionnement et un changement de stage. Les quatre cas du sélecteur et du rail, avec succès ou échec, ont ensuite conservé les stages et les cadres.
- Les icônes sous la vignette ne déclenchaient aucun glisser. Les tests comparent la fenêtre du clic à celle du glisser en vue empilée, en perspective et en mosaïque avec deux fenêtres de la même application. Les deux rendus AppKit au repos sont identiques.
- Les anciens enregistrements du rail sans numéro de processus conservent leur mécanisme de repli. La référence d'accessibilité en mémoire suppose une observation préalable du plein écran. À défaut, Roadie essaie les mécanismes de macOS déjà utilisés.

## Contrôle en situation

Sur un Mac avec Accessibilité, ouvrir deux fenêtres Brave, mettre une vidéo en plein écran natif, rejoindre une autre application puis revenir à la vidéo par le sélecteur. Vérifier la fenêtre, le clavier et l'absence de changement du stage initial. Répéter depuis l'icône du rail. Pour un glisser, utiliser ensuite deux fenêtres ordinaires de la même application dans un stage. Cliquer sur l'icône et identifier la fenêtre sélectionnée. Glisser cette icône vers le stage voisin et vérifier que seule cette fenêtre a rejoint la destination.

La simulation ne couvre pas le lecteur Netflix ni le geste de bout en bout sur le bureau personnel.

## Résultats automatisés

La suite de confirmation en série a réussi les 2 804 tests Swift des 409 suites. Une passe précédente a signalé huit échecs de dépôt avec regroupement en onglets. Ces tests consultent l'état réel de la touche Option. Les huit ont réussi isolément, puis dans la suite complète, sans modification intermédiaire du code. Les 34 tests des scripts et le contrôle Ruff ont réussi.
