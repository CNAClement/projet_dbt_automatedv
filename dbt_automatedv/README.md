Lancer commande DBt avec : 
/projet_dbt_automatedv$ uv run dbt run --project-dir dbt_automatedv/ --profiles-dir dbt_automatedv/

## Organisation des données

Les tables `main.raw_*` chargées par Python constituent la zone d'atterrissage.
Les répertoires dbt séparent les responsabilités, sans changer les schémas DuckDB :

- [sources](models/sources/) : déclarations des tables brutes par domaine
  ([IRVE](models/sources/_sources_irve.yml) et [LD6](models/sources/_sources_ld6.yml)).
  Elles restent accessibles via `source('raw', ...)` dans tout le projet.
- [staging](models/staging/) : préparation technique des sources. La table
  [stg_pdc_prive](models/staging/stg_pdc_prive.sql) construit `id_station` à partir
  des coordonnées. Le public possède déjà `id_pdc` et utilise directement le brut.
  Deux vues normalisent les noms de colonnes BANATIC département et région.
- [hashed_staging_layer](models/hashed_staging_layer/) : une vue AutomateDV par
  source IRVE et LD6, plus une vue par retour enrichi Ecube (12 vues au total).
- [enrichment/ecube](models/enrichment/ecube/) : simulation des corrections et
  ajouts du partenaire. Les intermédiaires sont éphémères et les deux retours
  sont reconstruits en tables. Ce n'est pas une zone de conservation du brut.

## Hashed staging : une macro et un paramétrage YAML

**Évolution possible :** un module Python pourrait générer les fichiers SQL avant
le lancement de dbt. On éviterait de maintenir vingt fois la même ligne et on
pourrait piloter l'ingestion et le staging depuis les mêmes [métadonnées JSON](../parm/).
Le générateur pourrait vérifier les colonnes référencées et produire le paramétrage
dbt. Les clés métier et les attributs à historiser resteraient des choix explicites.

Pour l'instant, on garde un fichier par vue pour que dbt puisse identifier,
sélectionner et tester chaque modèle et suivre ses dépendances sans étape de
génération. Chaque fichier contient uniquement `{{ generate_hashed_stage() }}`.
La [macro](macros/generate_hashed_stage.sql) utilise le nom du modèle comme clé
dans `vars.hashed_staging` de [dbt_project.yml](dbt_project.yml). AutomateDV
construit le SQL. Deux adaptations DuckDB fournissent les guillemets d'identifiants
et le MD5 binaire sur 16 octets, sans modifier le package.

Depuis la racine, après ingestion des dix sources, construire les vues **avec
leurs dépendances** (`+`) :

```sh
uv run dbt build --project-dir dbt_automatedv --profiles-dir dbt_automatedv -s +hashed_staging_layer
```

### Hypothèses métier à valider avant le Raw Vault

Les clés identifient des entités, pas nécessairement des lignes uniques. Les
millésimes successifs restent dans les vues sans entrer dans les clés ni dans
les hashdiffs. Chaque hashdiff couvre uniquement les attributs listés dans le
YAML : une nouvelle colonne brute ne déclenche donc pas de changement à elle seule.

| Modèle (sans `hstg_`) | Clé métier proposée | Ce que suit le hashdiff |
| --- | --- | --- |
| `pdc_public` | `ID_PDC` supposé stable entre opérateurs | Opérateur et mesures de charge, énergie et prix |
| `pdc_prive` | `id_station` de `stg_pdc_prive` ; deux stations aux mêmes coordonnées seraient confondues | Opérateur, puissance, disponibilité et mesures d'usage |
| `retour_ecube_enrichi` | `ID_PDC` comme dans le brut public ; `id_station` identifie la station associée | Mesures corrigées et, séparément, descriptif et indicateurs Ecube |
| `retour_ecube_prive_enrichi` | `id_station` comme dans le staging privé | Mesures corrigées et, séparément, descriptif et indicateurs Ecube |
| `tb_banatic_commune` | `code_insee_de_la_commune` | Nom, SIREN et département |
| `tb_banatic_departement` | `code_du_departement` | Nom, SIREN et région |
| `tb_banatic_region` | `code` | Nom et SIREN |
| `intercommunalites` | `n__siren` pour le groupement, `siren_membre` pour le membre et paire ordonnée pour le lien | Groupement uniquement : nom, nature juridique et commune siège |
| `metadonnees_commune` | `code` supposé équivalent au code INSEE | Libellé, type, dates, chef-lieu et catégorie juridique |
| `metadonnees_departements` | `code` supposé équivalent au code département BANATIC | Libellé, type, création et chef-lieu |
| `metadonnees_region` | `code` supposé équivalent au code région BANATIC | Libellé, type, création et chef-lieu |
| `metadonnees_intercommunalite` | `code` supposé équivalent au SIREN du groupement | Libellé, type, dates, chef-lieu et catégorie juridique |

Vérifier les formats des codes entre sources, notamment les zéros initiaux,
avant de rapprocher les clés. Par défaut, `RECORD_SOURCE` reprend `FICHIER_SOURCE`.
Pour les retours, il vaut `ECUBE_PUBLIC` ou `ECUBE_PRIVE`, y compris pour les
ajouts sans CSV d'origine. `FICHIER_SOURCE` reste inchangé.
On ne fabrique pas de `LOAD_DATETIME` à partir de l'heure de lecture d'une vue :
un horodatage d'ingestion persistant reste à prévoir pour le Raw Vault.

### Ajouter une source

1. Déclarer la source dans [sources](models/sources/) si nécessaire. Pour les
   noms contenant espaces ou accents, voir la [normalisation BANATIC](macros/normaliser_banatic.sql)
   effectuée avant AutomateDV.
2. Ajouter `hstg_<nom>` sous `vars.hashed_staging` avec `source_model` (mapping
   `{raw: raw_<nom>}` pour une source, nom simple pour un modèle dbt) et
   `hashed_columns`. Une liste ordonnée définit une clé composite ; pour un
   hashdiff, renseigner `is_hashdiff: true` et `columns`.
   `derived_columns` remplace les dérivations par défaut : y inclure `RECORD_SOURCE`
   si la provenance doit être conservée. `null_columns` et `ranked_columns` sont optionnels.
3. Copier [hstg_pdc_public.sql](models/hashed_staging_layer/hstg_pdc_public.sql)
   sous le nom `hstg_<nom>.sql` et lancer la commande ci-dessus.

## Retours Ecube simulés

Depuis la racine du dépôt, après ingestion des deux flux IRVE et fermeture des autres
connexions DuckDB :

```sh
uv run dbt build --project-dir dbt_automatedv --profiles-dir dbt_automatedv -s +retour_ecube_enrichi +retour_ecube_prive_enrichi
```

Le [flux privé](models/enrichment/ecube/retour_ecube_prive_enrichi.md) passe par la table
`stg_pdc_prive` pour créer sa clé station. Son grain est `(ID_STATION, MILLESIME)`.
Les deux retours partagent le [référentiel de communes](models/enrichment/ecube/int_ecube_communes.sql)
et les [règles Ecube](macros/ecube.sql).

### Flux public

Le [guide pas à pas](models/enrichment/ecube/retour_ecube_enrichi.md) explique comment
dbt compile deux modèles éphémères (inventaire, puis mesures) dans le
[modèle final](models/enrichment/ecube/retour_ecube_enrichi.sql). Ce dernier reconstruit
`main.retour_ecube_enrichi` à partir de `source('raw', 'raw_pdc_public')`.
Il ne modifie ni le brut ni les CSV. Le grain est `(ID_PDC, MILLESIME)`.
`OPERATEUR` existe déjà dans le brut. `FICHIER_SOURCE` désigne le CSV d'origine
et reste nul pour un point absent du brut.
Pour comparer le brut et le retour dans les vues `hstg_*`, joindre sur
`PDC_HK` (public) ou `STATION_HK` (privé) et `MILLESIME`. Comparer uniquement
`MESURES_HASHDIFF` : taux de succès, énergie journalière et prix moyen, comme
dans le [contrôle des écarts](macros/controle_ecarts_ecube.sql). Une clé absente
du brut signale un ajout. `ECUBE_HASHDIFF` suit les autres attributs du retour ;
il ne se compare pas aux `PDC_HASHDIFF` et `STATION_HASHDIFF` du brut.

### Hypothèses du POC public

- La [macro de profil](macros/profil_pdc.sql) est partagée avec
  [l'analyse de génération du brut](analyses/simuler_pdc_public.sql).
  Cette dernière est un SELECT de simulation, pas une étape de chargement :
  `dbt compile -s simuler_pdc_public` avec les mêmes options de projet et de
  profil permet de récupérer le SQL produisant les mesures des 180 CSV.
  Les tarifs en €/kWh dépendent du profil de station et de l'année ; la
  consommation dépend aussi de la fréquentation du PDC et de la saison.
- Le jeu initial utilise `FR` + trois caractères opérateur + `E` + six chiffres.
  Chaque bloc de quatre numéros partage une station. Pour environ 8 % des PDC,
  un point supplémentaire suit les mêmes trimestres de présence, avec un `8`
  devant le suffixe numérique. Ce sont des identifiants fictifs, pas un
  référentiel AFIREV. Les tirages sont déterministes, sans appel externe.
- Par trimestre, environ 18 % des lignes brutes changent sur une seule mesure :
  succès ±1,25 point de pourcentage, énergie quotidienne ±8 % ou prix ±0,03 €/kWh.
  Les tests de proportions ciblent les volumes du POC, pas de petits échantillons.
- Les douze communes, les coordonnées proches de leur centre, la part de VE
  et l'appartenance au parc BDT (20 % des stations) servent à la démonstration.
  Les positions ne sont pas vérifiées sur les limites communales. La part de VE
  est commune à tous les points d'une ville pour un trimestre donné.
- `TRIMESTRE` est un libellé `AAAA-Tn`. `DATE_OUVERTURE_PDC` est une date
  (`strftime(date_ouverture_pdc, '%d/%m/%Y')` pour l'affichage). Les points
  présents au premier trimestre 2024 ont jusqu'à quatre ans d'historique ;
  les autres ouvrent pendant leur premier trimestre observé. `ANCIENNETE`
  est exprimée en mois révolus en fin de trimestre.
- Les jours actifs vont de l'ouverture ou du début du trimestre jusqu'à sa fin,
  bornes incluses. Énergie totale = kWh/jour × jours actifs (`DECIMAL(8,2)`).
  Le nombre de sessions est estimé à partir des kWh par session, puis divisé
  par les jours actifs pour la moyenne. La durée dépend de la puissance
  effective, inférieure au maximum. Utilisation = minutes de charge / minutes
  de la période active. Disponibilité, utilisation et part VE sont des fractions ;
  le succès de charge reste en pourcentage comme dans le brut.

