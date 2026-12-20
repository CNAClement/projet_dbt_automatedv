# Schémas des fichiers d'entrée

Les fichiers `pdc_public.json` et `pdc_prive.json` décrivent les CSV
correspondants. Ils constituent une première proposition de paramètres pour un
futur traitement ; ce ne sont pas des schémas natifs de chargement BigQuery.
Les chemins sont relatifs à la racine du projet. Les colonnes sont listées dans
l'ordre du CSV, avec leur nom exact et le type cible pour chaque base.

Le nom des fichiers suit le modèle `<millesime>_<operateur>.csv`, avec un
millésime tel que `2026T2`. Les valeurs décimales utilisent un point comme
séparateur décimal. Les taux sont des pourcentages ; `DECIMAL(4,2)` et
`NUMERIC(4,2)` permettent au maximum 99,99, et non 100,00.

Pour les fichiers privés :

- `Latitude et Longitude` est un champ CSV contenant un tableau JSON de deux
  nombres, dans l'ordre latitude puis longitude. Son nom contient des espaces.
  Le type indiqué est le type cible : une conversion sera nécessaire au
  chargement, notamment parce qu'un tableau BigQuery ne se charge pas
  directement depuis un champ CSV.
- `DATE_DE_MISE_EN_SERVICE` est au format jour/mois/année et nécessitera une
  conversion en date. `ANCIENNETE` est exprimée en années révolues à la fin
  du trimestre ou, pour le trimestre courant généré, au 11/12/2026.

Les longueurs `VARCHAR` indiquent les longueurs attendues, mais DuckDB ne les
impose pas. Les types BigQuery `STRING` ne les imposent pas non plus.
Les entiers ne limitent pas non plus les valeurs à trois chiffres : un futur
traitement pourra ajouter des contrôles si nécessaire.
