# Contrats

- roadie rules explain conserve les champs de sortie. Seule la règle retenue porte ses actions. Une règle après arrêt ne peut pas être déclarée appliquée.
- roadie window explain [numéro] distingue la décision actuelle du dernier placement connu de cette fenêtre, en français et en anglais.
- roadie events tail [N] --redacted produit des lignes JSON de partage limitées aux métadonnées, même sur les anciens fichiers.
- roadie windows list reste local. roadie query windows utilise le service actif. Leurs structures JSON restent distinctes.

- En cas d'arrêt, notEvaluated contient les noms des règles actives non examinées. Les actions annoncées par la décision décrivent la politique retenue. Seule la relecture du placement confirme une géométrie.
- Lors d'une restauration manuelle, identityMismatches précise le nombre de correspondances ambiguës parmi les fenêtres manquantes (missing). Sans identifiant de processus enregistré, le nom de l'application et le titre doivent aussi être présents et identiques. Le code de sortie continue à dépendre des échecs d'écriture.
