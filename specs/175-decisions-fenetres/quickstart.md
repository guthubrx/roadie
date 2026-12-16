# Vérifier la session

Depuis la racine du dépôt, exécuter les contrôles suivants.

```sh
./scripts/test --no-parallel
python3 -I -B -m unittest discover -s scripts/tests
roadie daemon health --json
roadie events tail 5 --redacted
roadie window explain
```

Vérifier le refus d'une identité remplacée sur doublure, sans déplacer de fenêtre réelle. Le diagnostic peut signaler une absence de tentative. Une ligne de partage ne doit livrer aucune donnée de fenêtre. La référence du service doit correspondre à la version installée.
