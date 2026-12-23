# Schémas des fichiers d'entrée

Depuis la racine, lancer `uv run python src/ingest.py` pour tous les dépôts
ou ajouter `LD6`, `IRVE`, `pdc_public` ou `pdc_prive` pour limiter le traitement.
Les scripts historiques `src/pdc_public.py` et `src/pdc_prive.py` restent utilisables.
Tests isolés : `uv run python -m unittest discover -s src`.

Chaque JSON correspond à une table `main.raw_<nom du JSON>` dans
`data/warehouse.duckdb`. Les CSV UTF-8 sont contrôlés par nom de colonne,
quel que soit l'ordre. `FICHIER_SOURCE` conserve le nom d'origine.

```text
jeux_de_donnees/
  IRVE/{input,traité,KO}/{pdc_public,pdc_prive}/
  LD6/{input,traité,KO}/
```

Déposer les nouveaux CSV dans `input`. Chaque fichier est chargé en une
instruction DuckDB, puis déplacé dans `traité`. Un fichier invalide ou dont
le nom existe déjà dans `traité` part dans `KO` (code de sortie 1).
Les archives existantes ne sont pas écrasées. Les exemples sont déjà chargés.

## LD6

Les huit schémas reprennent les colonnes source du mapping, y compris les
accents et les libellés longs. Les dates sont ISO et les autres valeurs
brutes restent en texte, notamment les codes avec zéro initial.

- `tb_banatic_commune`, `tb_banatic_departement`, `tb_banatic_region` et
  `intercommunalites` : suffixe `_AAAAMMJJ.csv`. `MILLESIME` conserve les
  huit chiffres de la date valide, sans les réduire au trimestre. Le suffixe
  prime sur l'éventuelle colonne CSV `millesime`. Les exemples synthétiques
  couvrent les douze fins de trimestre de 2024 à 2026.
- `metadonnees_commune.csv` et `metadonnees_commune_AAAA.csv` alimentent
  la même table. L'année du nom prime quand elle existe (exemples 2023 et 2024).
- Les fichiers sans suffixe conservent le `millesime` fourni si le mapping
  en prévoit un. Aucune date n'est inventée pour les autres.

## IRVE

Le nom des fichiers suit le modèle `<millesime>_<operateur>.csv`, avec un
millésime tel que `2026T2`. Les valeurs décimales utilisent un point comme
séparateur décimal. Les taux sont des pourcentages ; `DECIMAL(4,2)` et
`NUMERIC(4,2)` permettent au maximum 99,99, et non 100,00.

Pour les fichiers privés :

- `PUISSANCE` est la puissance moyenne de la station en kW (`DECIMAL(8,2)`).
  Pour une ancienne base encore en `DECIMAL(4,2)`, élargir la colonne avant
  la prochaine ingestion : `ALTER TABLE raw_pdc_prive ALTER PUISSANCE TYPE DECIMAL(8,2);`.
  Cela ne réimporte pas les CSV déjà traités. La base fournie est synchronisée.
- `Latitude et Longitude` est un champ CSV contenant un tableau JSON de deux
  nombres, dans l'ordre latitude puis longitude. Son nom contient des espaces.
  DuckDB le charge en `DOUBLE[]`. Les alias du mapping (`CoordonneesXY`,
  `Adresse_Postale_Numéro`, `ANCIENNETÉ`, `TAUX_DE_SUCCES_DE_CHARGE`) sont
  acceptés sans renommer les colonnes RAW utilisées par dbt. Si le fichier
  ne fournit pas `NOM_PLATEFORME`, la valeur chargée est `NULL`.
- `DATE_DE_MISE_EN_SERVICE` est lue au format jour/mois/année.
  `ANCIENNETE` est exprimée en années révolues à la fin
  du trimestre ou, pour le trimestre courant généré, au 11/12/2026.

Les longueurs `VARCHAR` indiquent les longueurs attendues, mais DuckDB ne les
impose pas. Les types BigQuery `STRING` ne les imposent pas non plus.
Les entiers ne limitent pas non plus les valeurs à trois chiffres : un futur
traitement pourra ajouter des contrôles si nécessaire.
