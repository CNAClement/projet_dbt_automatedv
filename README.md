# POC Data Vault — données IRVE et territoriales

Ce document donne le contexte métier à réutiliser dans les échanges avec une IA.
Pour les noms SQL, les types et le mapping statique/dynamique des quatre tables
IRVE, lire [Structures IRVE](docs/structures_irve.md). Pour l’exécution locale,
voir le [guide dbt](dbt_automatedv/README.md).

- **IRVE** : infrastructure de recharge de véhicules électriques. Un **PDC**
  est un point de charge ; une **station** regroupe un ou plusieurs points.
  Les deux flux n’ont pas la même granularité : le public décrit des points,
  le privé décrit des stations. Ne pas joindre leurs identifiants de station :
  ils sont construits différemment et aucun rapprochement n’est fourni.
- **Collecte** : les fichiers IRVE sont regroupés en tables multi-trimestres.
  Le nom `<millesime>_<operateur>.csv` fournit le millésime (`AAAATn`) et
  l’opérateur. `FICHIER_SOURCE` garde la provenance. Les données territoriales
  (BANATIC, métadonnées INSEE et intercommunalités) constituent un autre domaine.
- **Préparation** : le public fournit déjà `ID_PDC`. Pour le privé, dbt
  décompose le tableau `[latitude, longitude]` et construit `id_station`
  à partir des deux coordonnées. Ce choix de POC identifie une position, pas
  une station dans un référentiel : deux stations aux mêmes coordonnées
  seraient confondues.
- **Ecube** : le partenaire externe est simulé localement par dbt, sans
  appel externe. Ses retours ajoutent des points publics et des stations
  privées, corrigent certaines mesures (prix, succès ou énergie) et ajoutent
  des colonnes descriptives ou des indicateurs. Les ajouts simulés ont un
  `FICHIER_SOURCE` nul. Les valeurs fictives sont cohérentes pour le POC,
  mais ne constituent pas des observations réelles.
- **Data Vault** : la [couche hashed staging](dbt_automatedv/models/hashed_staging_layer/)
  ajoute avec AutomateDV les clés techniques, les hashdiffs et la provenance
  nécessaires au [Raw Vault](dbt_automatedv/models/raw_vault/). La collecte
  puis les retours Ecube alimentent les mêmes satellites en incrémental
  ([procédure de chargement](dbt_automatedv/README.md#raw-vault)).
  Le rapprochement entre les groupes de PDC publics et les stations privées
  repose exclusivement sur un référentiel factice. La classification métier des
  indicateurs sert au mapping, sans modifier le grain ni signifier
  qu’un champ classé « statique » est invariant dans le temps.

## Exécution avec Docker

Construire les deux images depuis la racine du dépôt :

```sh
docker build -f Dockerfile.ingestion -t automatedv-ingestion .
docker build -f Dockerfile.dbt -t automatedv-dbt .
```

Monter les données hors des images et exécuter l'ingestion avant dbt :

```sh
mkdir -p data jeux_de_donnees
docker run --rm \
  -v "$PWD/data:/app/data" \
  -v "$PWD/jeux_de_donnees:/app/jeux_de_donnees" \
  automatedv-ingestion

docker run --rm \
  -v "$PWD/data:/app/data" \
  automatedv-dbt
```

L'ingestion traite tous les flux et déplace les CSV vers `traité` ou `KO`.
Le conteneur dbt exécute `dbt build`. Les deux utilisent la même base persistante
`data/warehouse.duckdb` : ne pas les exécuter simultanément. Les dossiers montés
doivent être accessibles en écriture. Par défaut, les conteneurs s'exécutent en
tant que root et peuvent créer des fichiers appartenant à root sur l'hôte.
Tester d'abord sur des copies des données. Pour choisir un flux ou une commande
dbt spécifique, remplacer la commande par défaut de l'image avec `docker run`.