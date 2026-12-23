# Structures SQL IRVE — référence pour le mapping

Les noms ci-dessous sont les identifiants DuckDB, présentés en minuscules
(insensibles à la casse). Les types sont DuckDB ; `VARCHAR` couvre aussi les
codes postaux et INSEE, dont il faut conserver les zéros initiaux. Les quatre
structures précèdent le hashed staging : ne pas y chercher les colonnes
`*_HK`, `*_HASHDIFF` ou `RECORD_SOURCE`.

Le [CSV de mapping Raw Vault](mapping_datavault_unifie.csv) utilise les quatre
vues `hstg_` correspondantes. Voir les [règles de lecture du mapping](#règles-de-lecture-du-mapping-raw-vault).

## `pdc_public` → `main.raw_pdc_public`

Entrée issue des [CSV publics](../parm/pdc_public.json). Grain attendu :
un point de charge et un millésime (`id_pdc`, `millesime`).

| Colonne(s) | Type | Signification |
| --- | --- | --- |
| `id_pdc` | `VARCHAR` | Identifiant du point de charge |
| `taux_de_succes_de_charge` | `DECIMAL(4,2)` | Succès de charge en pourcentage (95 = 95 %) |
| `kwh_distribue_par_jour` | `DECIMAL(5,2)` | Énergie moyenne distribuée en kWh/jour |
| `prix_moyen_de_vente` | `DECIMAL(3,2)` | Prix moyen en €/kWh |
| `millesime`, `operateur`, `fichier_source` | `VARCHAR` | Trimestre `AAAATn`, opérateur et nom du CSV |

## `pdc_prive` (transformé) → `main.stg_pdc_prive`

[Modèle dbt](../dbt_automatedv/models/staging/stg_pdc_prive.sql) construit à partir des
[CSV privés](../parm/pdc_prive.json). Grain attendu : une station et un millésime
(`id_station`, `millesime`). Le tableau brut `Latitude et Longitude` est remplacé
par `latitude`, `longitude` et `id_station` (`<latitude>-<longitude>`, sans
zéros décimaux finaux superflus).

| Colonne(s) | Type | Signification |
| --- | --- | --- |
| `id_station` | `VARCHAR` | Identifiant construit à partir des coordonnées |
| `nom_plateforme` | `VARCHAR` | Nom de plateforme, facultatif |
| `adresse_postale_numero`, `adresse_postale_rue`, `adresse_postale_code_postal`, `adresse_postale_ville` | `VARCHAR` | Adresse de la station |
| `date_de_mise_en_service` | `DATE` | Date de mise en service |
| `anciennete` | `INTEGER` | Ancienneté fournie en années |
| `puissance` | `DECIMAL(8,2)` | Puissance en kW |
| `taux_de_success_de_charge`, `taux_de_disponibilite` | `DECIMAL(4,2)` | Succès (nom privé avec `success`) et disponibilité, sur une échelle de 0 à 100 |
| `kwh_distribue_par_jour` | `DECIMAL(5,2)` | Énergie moyenne distribuée en kWh/jour |
| `nbre_de_sessions_par_jour` | `INTEGER` | Moyenne journalière de sessions fournie à l’entier |
| `prix_moyen_de_vente` | `DECIMAL(3,2)` | Prix moyen en €/kWh |
| `millesime`, `operateur`, `fichier_source` | `VARCHAR` | Trimestre `AAAATn`, opérateur et nom du CSV |
| `latitude`, `longitude` | `DECIMAL(11,9)` | Coordonnées séparées en degrés décimaux |

## Règle de classement pour les deux retours Ecube

Seuls les indicateurs métier explicitement listés comme **dynamiques** ci-dessous
font partie de ce groupe de mapping. Les autres colonnes sont **statiques au
sens du mapping** ; elles incluent des clés, de la provenance et des champs
hérités. « Statique » ne signifie pas invariant : par exemple le millésime
ou la part de VE peuvent varier. Ne pas mapper
une colonne héritée et son équivalent métier comme deux indicateurs distincts.

Pour les deux retours, le nombre de jours avec données valides est **simulé** :
on suppose valides tous les jours actifs dans le trimestre. Ce n’est pas un
comptage de mesures journalières. Le premier et le dernier jour sont inclus.

## `retour_ecube_prive` → `main.retour_ecube_prive_enrichi`

[Modèle dbt](../dbt_automatedv/models/enrichment/ecube/retour_ecube_prive_enrichi.sql).
Grain : une station par millésime (`id_station`, `millesime`). Le retour conserve
les colonnes de `stg_pdc_prive` sauf `puissance`, renommée `puissance_moyenne_sta`.
Les valeurs d’origine de prix, succès et énergie sont corrigées pour certaines
lignes. `fichier_source` est nul pour les stations ajoutées par Ecube.

### Dynamiques (4)

| Colonne | Type | Signification et provenance |
| --- | --- | --- |
| `prix_moyen_sta` | `DECIMAL(6,4)` | Prix moyen de recharge en €/kWh TTC (convention POC), repris de `prix_moyen_de_vente` après correction. Quatre décimales de stockage, sans inventer de précision supplémentaire. |
| `taux_de_dispo_moyen_sta` | `DECIMAL(6,4)` | Disponibilité sur `[0, 1]` (`0.9521` = 95,21 %) ; `taux_de_disponibilite / 100`. |
| `nb_de_jours_avec_donnees_valides_sta` | `INTEGER` | Du début du trimestre ou de la mise en service si elle est postérieure, jusqu’à la fin du trimestre. Nul si la date est inconnue, zéro si la mise en service est après le trimestre. |
| `nombre_de_sessions_sta_par_jour_moyen` | `DECIMAL(5,2)` | Reprend `nbre_de_sessions_par_jour` (simulé pour les stations ajoutées), sans nouveau calcul de moyenne. |

### Statiques pour le mapping (24)

Les 18 colonnes héritées de `stg_pdc_prive` hors `puissance` (dont
`prix_moyen_de_vente`, `taux_de_disponibilite` et `nbre_de_sessions_par_jour`,
conservés pour compatibilité), plus :

| Colonne(s) | Type | Signification |
| --- | --- | --- |
| `nom_region`, `nom_departement` | `VARCHAR` | Rattachement territorial simulé par la ville postale |
| `part_ve` | `DECIMAL(5,4)` | Part simulée de véhicules électriques de la commune pour le trimestre |
| `parc_bdt` | `BOOLEAN` | Appartenance simulée au parc BDT |
| `segment_puissance_sta` | `VARCHAR` | Classe de puissance |
| `puissance_moyenne_sta` | `DECIMAL(8,2)` | `puissance` de la station, sans agrégation |

## `retour_ecube_public` → `main.retour_ecube_enrichi`

[Modèle dbt](../dbt_automatedv/models/enrichment/ecube/retour_ecube_enrichi.sql).
Grain : un point par millésime (`id_pdc`, `millesime`). La station associée
est simulée et peut regrouper plusieurs points. `fichier_source` est nul pour
les points ajoutés par Ecube.

### Dynamiques (10)

| Indicateur métier | Colonne SQL | Type |
| --- | --- | --- |
| Prix moyen PDC (€/kWh) | `prix_moyen_de_vente` | `DECIMAL(3,2)` |
| Taux de succès de charge PDC (0 à 100) | `taux_de_succes_de_charge` | `DECIMAL(4,2)` |
| Taux de disponibilité moyen PDC (0 à 1) | `taux_de_dispo_moyen_pdc` | `DECIMAL(6,4)` |
| Taux d’utilisation moyen PDC (0 à 1) | `taux_dutilisation_moyen_pdc` | `DECIMAL(6,4)` |
| Durée moyenne PDC (minutes par session) | `duree_moyenne_pdc_en_min` | `INTEGER` |
| Nombre total de sessions PDC | `nombre_total_de_sessions_pdc` | `INTEGER` |
| Nombre de jours avec données valides PDC | `nb_de_jours_avec_donnees_valides_pdc` | `INTEGER` |
| Nombre de sessions PDC par jour moyen | `nombre_de_sessions_pdc_par_jour_moyenne` | `DECIMAL(5,2)` |
| Énergie délivrée totale PDC (kWh) | `energie_delivree_totale_pdc` | `DECIMAL(8,2)` |
| Énergie moyenne délivrée par jour PDC (kWh/jour) | `kwh_distribue_par_jour` | `DECIMAL(5,2)` |

### Autres colonnes de la table (22)

| Colonne(s) | Type | Signification |
| --- | --- | --- |
| `id_pdc`, `id_station`, `nom_station` | `VARCHAR` | Point et station associée |
| `millesime`, `trimestre`, `operateur`, `fichier_source` | `VARCHAR` | Trimestre `AAAATn`, libellé `AAAA-Tn`, opérateur et provenance |
| `date_ouverture_pdc` | `DATE` | Mise en service simulée du point |
| `anciennete` | `INTEGER` | Mois révolus à la fin du trimestre (contrairement au privé, en années) |
| `moyen_de_paiement_pdc`, `segment_puissance_pdc` | `VARCHAR` | Moyen de paiement et classe de puissance |
| `puissance_max_pdc` | `DECIMAL(8,2)` | Puissance maximale du point en kW |
| `nom_region`, `nom_departement`, `code_commune`, `nom_commune` | `VARCHAR` | Localisation administrative simulée |
| `latitude_pdc`, `longitude_pdc` | `DECIMAL(11,9)` | Coordonnées simulées |
| `type_de_site`, `sous_type_de_site` | `VARCHAR` | Catégorie du lieu de recharge |
| `part_ve` | `DECIMAL(5,4)` | Part simulée de véhicules électriques de la commune pour le trimestre |
| `parc_bdt` | `BOOLEAN` | Appartenance simulée au parc BDT |

## Règles de lecture du mapping Raw Vault

- **Sources et BK.** Une ligne par colonne cible et par source. `cle_metier`
  désigne la BK cible (ou la paire ordonnée pour un lien), pas une expression
  SQL. Le hub Station reçoit `id_station` uniquement des deux sources privées.
  Le hub PDC reçoit `id_pdc` uniquement des deux sources publiques.
- **Lien PDC–Station.** L’`id_station` du retour public désigne un groupe de
  PDC, pas une clé géographique privée. Pour les trois liens publics impliquant
  une station, le [référentiel simulé](../dbt_automatedv/models/raw_vault/referentiels/ref_simule_factice_stations.sql)
  remplace cet identifiant par une BK du hub Station. Les correspondances
  sont fictives, pas des rapprochements géographiques.
- **Opérateur et plateforme.** À défaut de référentiel d’identifiants,
  `operateur` et `nom_plateforme` servent de BK provisoires et de libellés.
  Les quatre vues portent `operateur` ; seules les deux vues privées portent
  `nom_plateforme`. Ne pas créer de plateforme ni de lien sur un nom absent.
- **Satellites Station.** `_1` décrit la station, `_2` reçoit ses indicateurs
  et `_3` le flag simulé `parc_bdt`, disponible dans le retour Ecube privé.
  Aucune source publique n’alimente ces satellites. Le privé d’origine alimente `_2` ;
  convertir sa disponibilité de 0–100 vers 0–1, contrairement au retour qui
  expose déjà une fraction. La disponibilité n’est pas un flag Parc BdT.
- **Satellites PDC.** `_1` décrit le point ; `_2` reçoit les mesures des deux
  sources publiques, dont l’énergie journalière. Pour une cible de succès sur
  0–1 comme dans Confluence, convertir les taux de succès sources de 0–100.
- **Période et provenance.** `MILLESIME` et `FICHIER_SOURCE` sont du contexte,
  pas du descriptif à inclure dans un hashdiff statique. Conserver la période
  également pour les satellites de mesures. Le CSV ne suppose ni priorité
  entre les deux versions d’une donnée ni horodatage de réception disponible.
- **Commune.** Seul Ecube public expose le code INSEE. Il alimente aussi le hub
  Commune pour couvrir les codes absents du jeu BANATIC et permet le lien
  Station–Commune et le satellite de part de VE, au grain commune et trimestre.
  Le retour privé expose une part de VE mais pas de code INSEE ; aucune jointure
  sur un simple libellé de ville n’est supposée.
- **Contrôle de couverture.** Le CSV référence, en colonnes source distinctes,
  **13 hors satellites de mesures et 10 mesures** pour Ecube public, **17 hors
  satellites de mesures et 4 mesures** pour Ecube privé. Les clés, le contexte,
  le flag BdT et la part de VE ne sont pas des attributs de `_1` par nature.
  `trimestre` est redondant avec `millesime` ; ne pas charger les anciens alias
  privés du prix, de la disponibilité et des sessions en plus de leurs
  équivalents métier. En complément du CSV, le satellite de mesures Station
  conserve l’ancienneté, le succès et l’énergie journalière aussi côté Ecube
  pour ne perdre ni les corrections ni les valeurs des stations ajoutées. L’ancienneté privée
  d’origine est fournie en années, contrairement à l’attendu Confluence en mois.
