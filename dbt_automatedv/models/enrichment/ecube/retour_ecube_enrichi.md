# Retour Ecube : suivre un point de charge du CSV à la table enrichie

Le [modèle SQL](retour_ecube_enrichi.sql) simule le retour d'un partenaire.
Il ne met pas à jour le fichier reçu : il construit une autre table, avec
**une ligne par couple `(ID_PDC, MILLESIME)`**. Les règles et les proportions
ci-dessous sont des hypothèses du POC, pas des règles communiquées par Ecube.

Exemple suivi dans le [CSV ETotem](../../../../jeux_de_donnees/IRVE/traité/pdc_public/2024T2_ETotem.csv) :

| PDC | Millésime | Succès | kWh/jour | Prix brut | Prix retourné |
|---|---|---:|---:|---:|---:|
| `FRETOE000005` | `2024T2` | 95,84 % | 18,54 | 0,34 €/kWh | 0,31 €/kWh |

## Avant le SQL métier : qui fait quoi ?

Imaginons que tu saches déjà écrire `select * from raw_pdc_public`. DuckDB
sait exécuter cette instruction. Mais comment indiquer à un collègue de quel
fichier vient chaque transformation, dans quel ordre les lancer et comment
vérifier le résultat ? C'est ici qu'intervient **dbt**.

- **Python** a chargé les CSV dans une table existante. Pour dbt, cette
  entrée est une **source** : il la lit, il ne la reconstruit pas.
- **dbt** organise des requêtes SQL, leurs dépendances, leur documentation et
  leurs tests. Un **modèle SQL** est ici un fichier `.sql` qui décrit avec
  un `SELECT` le résultat voulu. Son nom par défaut est celui du fichier
  sans l'extension. Un modèle n'est pas forcément une table.
- **DuckDB** est le moteur de base de données : il lit les lignes, calcule
  les résultats et les enregistre quand dbt lui en donne l'instruction.

### Premier concept : la compilation et les dépendances

Voici trois lignes que tu pourrais écrire dans un modèle dbt :

```sql
{{ config(materialized='table') }}
select id_pdc, millesime
from {{ source('raw', 'raw_pdc_public') }}
```

Les doubles accolades délimitent du **Jinja**, un langage de génération de
texte. Ne colle pas ce bloc tel quel dans DuckDB : il ne connaît pas Jinja.
`config` donne une instruction à dbt et disparaît du `SELECT`. `source` prend
le nom logique de la source et celui de la table, déclarés dans
[_sources_irve.yml](../../sources/_sources_irve.yml). Ici le nom logique `raw` pointe
vers le schéma physique `main`. **Compiler**, c'est notamment traduire le
modèle en SQL compréhensible par la base. Le résultat ressemble à ceci :

```sql
select id_pdc, millesime
from "warehouse"."main"."raw_pdc_public"
```

Pour lire un **autre modèle dbt**, on écrit `{{ ref('nom_du_modele') }}`.
Pourquoi ne pas simplement écrire le nom de sa table ? Parce que dbt utilise
`ref` pour déterminer à la fois **quoi lire** et **de quel modèle on dépend**.
Il peut ainsi ordonner les transformations, même si les noms de fichiers
ne sont pas dans le bon ordre alphabétique.

Le **DAG** (*Directed Acyclic Graph*) est ce graphe de dépendances : une
flèche va du fournisseur au consommateur et aucun chemin ne revient à son
point de départ. Le **lineage** est la filiation que l'on peut y suivre.
Voici le chemin principal des données, sans les branches de tests ni le
référentiel de communes que les deux retours partagent :

```text
raw_pdc_public                 source préexistante
       │ source(...)
       ▼
int_ecube_inventaire           quels points faut-il restituer ?
       │ ref(...)
       ▼
int_ecube_mesures              quelles valeurs faut-il retourner ?
       │ ref(...)
       ▼
retour_ecube_enrichi           où sont les points et quelle est leur activité ?
```

`int_` signifie ici « intermédiaire ». C'est un choix de nommage, pas une
commande dbt. Les appels à `ref()` créent les liens, pas le préfixe.

### Deuxième concept : que reste-t-il après l'exécution ?

La **matérialisation** est la stratégie choisie pour rendre le résultat d'un
modèle disponible. Supposons que tu veuilles réutiliser la liste des points
de charge dans une seconde requête. Voici trois possibilités :

| `materialized` | Ce que dbt crée dans DuckDB | Que se passe-t-il à la lecture ? |
|---|---|---|
| `table` | Une table contenant les lignes calculées | On lit le résultat du dernier chargement. |
| `view` | Une vue nommée, qui conserve la définition de la requête | DuckDB exécute la définition lors de la lecture. |
| `ephemeral` | Aucun objet autonome, même pas une table temporaire | dbt insère la requête dans celle du modèle consommateur. |

Pour comprendre la dernière ligne, commençons par du SQL ordinaire :

```sql
with points as (
    select id_pdc from main.raw_pdc_public where millesime = '2024T2'
)
select count(*) from points;
```

`points` est une **CTE** (*Common Table Expression*), un résultat nommé
valable seulement dans cette instruction. La requête suivante ne pourra pas
faire `select * from points`. Une CTE permet de raisonner en deux temps :
d'abord définir la population, ensuite la compter.

Un modèle **éphémère** permet de ranger cette première requête dans son
propre fichier et de lui donner une place dans le DAG. Lors de la compilation,
dbt transforme sa référence en CTE. Voici la structure simplifiée du SQL
effectivement compilé pour Ecube (les commentaires remplacent les calculs) :

```sql
with __dbt__cte__int_ecube_inventaire as (
    /* lecture du brut et ajouts */
),
__dbt__cte__int_ecube_mesures as (
    /* profils et corrections à partir de __dbt__cte__int_ecube_inventaire */
),
__dbt__cte__int_ecube_communes as ( /* ... */ ),
activite as (
    select /* ... */ from __dbt__cte__int_ecube_mesures /* ... */
)
/* suite des calculs et SELECT final */
```

**Quatre modèles pour dbt, une seule table de retour public dans DuckDB.** Le préfixe
`__dbt__cte__` est généré par dbt : utilise `ref()` dans tes modèles, pas ce
nom interne. Le résumé du `dbt build` public peut indiquer trois `no-op` : les trois
étapes ne nécessitent pas de création d'objet séparée. Leurs calculs sont
bien exécutés dans la requête finale.

Pourquoi ne pas tout rendre éphémère ? Les modèles en aval doivent pouvoir relire le
retour du partenaire sans refaire la simulation. D'où une table pour le
retour. Si plusieurs modèles coûteux réutilisaient le même intermédiaire,
son SQL pourrait être répété chez chaque consommateur ; une table pourrait
alors éviter ces recalculs. Si l'objectif était seulement de consulter
l'intermédiaire dans un client SQL, une vue suffirait. À l'inverse, nul
besoin d'un fichier par calcul : `energie`, `sessions` et `durees` restent
des CTE locales car elles servent ensemble à produire les indicateurs finaux.

### Troisième concept : pourquoi dbt peut-il refuser du SQL valide ?

**Analyser n'est pas exécuter.** Avant de demander à DuckDB de calculer des
lignes, dbt Fusion peut examiner le SQL : une colonne existe-t-elle dans
l'entrée ? La fonction est-elle connue ? Accepte-t-elle ce type d'argument ?
Quel type produit-elle ? C'est l'**analyse statique**. Elle aide par exemple
à repérer une faute de frappe avant de lancer un gros traitement.

Deux programmes distincts interviennent. Le moteur DuckDB dispose de ses
fonctions intégrées. L'analyseur de dbt s'appuie sur sa propre connaissance
du dialecte SQL et des signatures de fonctions. Les deux listes ne coïncident
pas nécessairement. Pour voir ce que **DuckDB** sait faire, essaie ceci
dans ta console SQL :

```sql
select md5('Ecube') as empreinte,
       md5_number_lower('Ecube') as nombre;
```

| Fonction | Résultat DuckDB | À quoi sert-il ici ? |
|---|---|---|
| `md5` | `ac64b98fa498af0ba70f346a598744cf` | Texte hexadécimal, utile pour visualiser l'empreinte. |
| `md5_number_lower` | `14935211082371043239` | Entier non signé, directement utilisable avec `% 100`. |

L'erreur reproduite avec dbt 2.0.19 en mode strict est précisément
`dbt0209: No function md5_number_lower`. Elle vise **la variante numérique
de DuckDB**, pas le principe du hachage MD5. Elle ne signifie pas que
DuckDB a essayé puis échoué. Remplacer la fonction par `md5()` ne serait
pas équivalent : le modulo attend un nombre, pas ce texte.

| Réglage `static_analysis` | Conséquence pour le projet |
|---|---|
| `strict` | Le projet demande l'analyse stricte par défaut. Ici, la fonction non reconnue bloque la compilation. |
| `baseline` | Conserve des vérifications mais tolère davantage de SQL spécifique au moteur. Notre requête compile et s'exécute. |
| `off` | Désactive l'analyse du modèle et de ses descendants, y compris les futurs consommateurs. |

Les trois modèles du chemin principal emploient cette fonction, directement ou via la
macro. Ils fixent donc localement `static_analysis='baseline'`. Le reste du
[projet](../../../dbt_project.yml) garde son réglage `strict`. Ce choix ne
modifie ni le calcul ni les données. Il ne garantit pas non plus que toutes
les erreurs seront détectées avant exécution. Voir la
[référence dbt](https://docs.getdbt.com/reference/resource-configs/static-analysis).

### Passons au cas ETotem

Lis [l'inventaire](int_ecube_inventaire.sql) pour les étapes 1 et 2,
[les mesures](int_ecube_mesures.sql) pour les étapes 3 à 5, puis
[le retour final](retour_ecube_enrichi.sql) pour les étapes 6 à 8.

## 1. `brut` : que nous a transmis l'opérateur ?

La requête lit les quatre champs du CSV (identifiant et trois mesures) et les
trois métadonnées ajoutées à l'ingestion (millésime, opérateur, fichier source).
À ce stade, rien n'est corrigé. Notre ligne vaut encore 0,34 €/kWh.

## 2. `int_ecube_inventaire` : quels PDC Ecube connaît-il ?

Le mot *inventaire* désigne la liste des points à restituer, avant de calculer
leurs caractéristiques. `UNION ALL` empile deux ensembles sans dédoublonnage :

1. Toutes les lignes de `brut`.
2. Pour environ 8 % des identifiants, une ligne supplémentaire **par trimestre
   de présence**. Le modèle insère un `8` après les six premiers caractères
   de l'identifiant. Par exemple, le suffixe `000005` deviendrait `8000005`
   si ce point était sélectionné. Cette plage est réservée au jeu de démonstration.

La ligne ajoutée reprend l'opérateur et le millésime, mais ses trois mesures
et son fichier source valent `NULL`. La suite utilise `fichier_source is null`
pour reconnaître ces lignes : elle suppose donc que chaque ligne brute a un
nom de fichier renseigné.

La condition `md5_number_lower(id_pdc || 'ajout') % 100 < 8` ne contient
**pas le millésime**. On sélectionne donc les mêmes identifiants au fil des
trimestres. Ce n'est pas un nouveau tirage à chaque exécution.

## 3. `profils` : quelles caractéristiques donner à chaque point ?

```sql
with profils as (
    {{ profil_pdc(ref('int_ecube_inventaire')) }}
)
```

`profil_pdc` est une [macro Jinja](../../../macros/profil_pdc.sql), pas une
fonction appelée par DuckDB pour chaque ligne. Une macro est une recette
réutilisable qui génère du SQL. On lit les parenthèses de l'intérieur vers
l'extérieur : `ref()` désigne le modèle d'inventaire, puis `profil_pdc`
reçoit cette référence comme argument `relation`. Dans la macro,
`from {{ relation }}` devient `from __dbt__cte__int_ecube_inventaire`.
La macro insère ainsi une requête complète dans
la CTE. Elle est aussi utilisée pour [simuler les mesures brutes](../../../analyses/simuler_pdc_public.sql).

**Résultat attendu :** autant de lignes que dans `int_ecube_inventaire`, avec les
colonnes d'origine et des colonnes de travail supplémentaires. Un *profil*
est ici un ensemble de caractéristiques permettant de simuler des mesures
compatibles entre elles. Ce n'est pas encore le retour corrigé.

### 3.1. `stations` dans la macro : regrouper les prises et dater le trimestre

- `left(id_pdc, 5)` conserve `FRETO`. Le `P` indique une station.
- `substr(id_pdc, 7)` extrait `000005`, converti en entier `5`.
  `1 + (5 - 1) // 4 = 2` : `//` est la division entière. Les prises 1 à 4
  correspondent à la station 1, les prises 5 à 8 à la station 2, etc.
- `lpad(..., 7, '0')` complète le numéro à gauche : `FRETOP0000002`.
- `make_date(2024, 3 * 2 - 2, 1)` donne le début du T2 : `2024-04-01`.

### 3.2. `profils` dans la macro : produire trois nombres de travail

Il y a **deux CTE nommées `profils`**. Celle de la macro n'est visible que
dans sa sous-requête. Celle du modèle contient le résultat complet de la macro.
La colonne `profil`, au singulier, n'est qu'un entier de cette ligne.

| Colonne | Entrée du hachage | Plage | Rôle | Exemple |
|---|---|---:|---|---:|
| `profil` | `id_station` | 0–99 | Caractéristiques communes à la station | 51 |
| `tirage` | `id_pdc \|\| millesime` | 0–9 999 | Variation par point et trimestre | 9 749 |
| `demande` | `id_pdc \|\| 'frequentation'` | 0–99 | Niveau de fréquentation propre au point | 53 |

### 3.3. `bornes` et sortie de la macro : traduire le profil en mesures

| `profil` | Puissance maximale | Tarif de base (€/kWh) | Volume de référence (kWh/jour) |
|---|---:|---:|---:|
| 0–54 | 22 kW | 0,32 | 48 |
| 55–79 | 50 kW | 0,43 | 95 |
| 80–94 | 150 kW | 0,54 | 175 |
| 95–99 | 300 kW | 0,59 | 235 |

Avec `profil = 51`, la première ligne s'applique. La macro calcule ensuite :

- `succes_simule` : `92 + 53 × 0,04 + 49 × 0,035`, soit **95,84 %** après
  arrondi. `49` est le reste de `9749 % 100`.
- `kwh_simule` : `48 × (0,10 + 0,90 × 0,53²) × (0,90 + 9749 / 50000)`,
  soit **18,54 kWh/jour**. Le facteur saisonnier vaut 1 au T2 et au T4,
  1,08 au T1 et 1,12 au T3.
- `prix_simule` : `0,32 + (51 % 9 - 4) × 0,01`, soit **0,34 €/kWh**.
  On ajoute aussi un centime par année écoulée depuis 2024.

Ces valeurs coïncident ici avec le brut, généré avec la même macro.
Dans le retour, elles servent à remplir les **nouveaux** PDC. Pour un point
déjà connu, la CTE `mesures` part des valeurs effectivement reçues.

## 4. `ecarts` : faut-il simuler une correction, et sur quelle période ?

```sql
ecarts as (
    select *,
        cast(md5_number_lower(id_pdc || millesime || 'correction') % 100 as integer) as correction,
        min(debut) over (partition by id_pdc) as debut_premier_trimestre,
        cast(debut + interval '3 months' - interval '1 day' as date) as fin
    from profils
)
```

`select *` conserve toutes les colonnes de `profils`. Les trois expressions
suivantes ajoutent trois colonnes. **Aucune mesure n'est encore modifiée.**
Le nom `ecarts` désigne la préparation des écarts à simuler, pas une comparaison
entre deux fichiers existants.

### 4.1. `correction` : décomposer le calcul

Voici une requête autonome à exécuter dans DuckDB :

```sql
select
    'FRETOE000005' || '2024T2' || 'correction' as texte,
    md5_number_lower(texte) as nombre,
    cast(nombre % 100 as integer) as correction;
```

| Étape | Résultat | Explication |
|---|---|---|
| `\|\|` | `FRETOE0000052024T2correction` | Concatène les trois textes, sans espace ni séparateur ajouté. |
| `md5_number_lower(texte)` | `4474291792732719413` | DuckDB calcule une empreinte MD5 et en retourne les 64 bits de poids faible sous forme d'entier non signé (`UBIGINT`). |
| `nombre % 100` | `13` | `%` est le modulo : le reste de la division entière par 100. |
| `cast(... as integer)` | `13` | Convertit ce petit résultat en entier SQL standard. Le `cast` ne choisit pas la correction. |

La fonction reçoit **un seul argument**, la chaîne concaténée. `lower` ne
signifie pas « mettre le texte en minuscules ». Les trois morceaux répondent
à trois besoins :

- `id_pdc` : pouvoir traiter deux points différemment ;
- `millesime` : permettre à un même point d'avoir un écart un trimestre et
  pas le suivant ;
- `'correction'` : texte constant choisi pour distinguer ce calcul du
  `tirage` déjà fondé sur le point et le millésime. Ce n'est ni une colonne,
  ni une instruction SQL, ni un paramètre spécial de MD5.

**Pourquoi pas `random()` ?** À entrée identique, le hachage donne le même
nombre. Reconstruire le modèle ne crée donc pas de faux changements pour
le futur Data Vault. Ici on utilise MD5 pour répartir les lignes, pas pour
détecter une modification des attributs : ce n'est pas un hashdiff.

**Pourquoi `% 100` ?** Pour obtenir 100 valeurs possibles, de 0 à 99.
En réserver 18 aux corrections vise environ 18 % des lignes brutes, sans
garantir ce pourcentage exact. `13` est un numéro de catégorie, **pas une
baisse de 13 %**. Plusieurs PDC peuvent avoir le même numéro.

### 4.2. `debut_premier_trimestre` : regarder l'historique sans perdre de lignes

`partition by id_pdc` regroupe logiquement toutes les lignes d'un point.
`min(debut) over (...)` reporte sa plus ancienne date de début sur chacune
de ses lignes. Contrairement à un `group by`, la fenêtre conserve chaque trimestre.
Notre point est présent dès le `2024-01-01`, même si la ligne étudiée commence
le `2024-04-01`. La première observation n'est pas la date réelle d'ouverture.

### 4.3. `fin` : trouver le dernier jour inclus

`2024-04-01 + 3 mois = 2024-07-01` ; moins un jour donne le `2024-06-30`.
Le `cast(... as date)` retire la composante horaire. Cette méthode respecte
les mois de longueurs différentes et les années bissextiles.

## 5. `int_ecube_mesures` : appliquer la décision

Chaque `case` teste d'abord `fichier_source is null`. Pour un ajout, les
trois valeurs simulées sont retenues. Sinon, le numéro calculé dans `ecarts`
choisit **au plus une** modification :

| `correction` | Mesure concernée | Opération sur le brut |
|---|---|---|
| 0–5 | Taux de succès | −1,25 point si le taux dépasse 96 %, sinon +1,25 point |
| 6–8 / 9–11 | kWh/jour | × 0,92 / × 1,08 |
| 12–14 / 15–17 | Prix | −0,03 / +0,03 €/kWh |
| 18–99 | Aucune | Conserver les trois mesures |

**Notre ligne :** `13` est compris entre 12 et 17, et inférieur à 15.
Le prix passe donc de **0,34 à 0,31 €/kWh**. Le succès et l'énergie restent
inchangés. Il ne s'agit pas d'un `UPDATE` sur le brut mais d'une nouvelle
valeur dans le `SELECT` du retour.

La date d'ouverture est simulée à partir de `debut_premier_trimestre`. Pour le
premier trimestre du jeu, on retranche 0 à 1 459 jours ; pour les nouveaux
arrivants, on ajoute 0 à 74 jours. Le calcul avec `'age'` dépend du point,
pas du millésime. Notre date est le **19/03/2022**.

## 6. `communes` et `activite` : où et combien de temps le point fonctionne-t-il ?

[int_ecube_communes](int_ecube_communes.sql) est un modèle éphémère partagé
avec le flux privé, écrit en SQL avec `values`. La sous-requête
`villes` numérote les 12 communes de 0 à 11 par code croissant. Le modulo
sur `id_station || 'ville'` choisit un numéro. Ici, le numéro 7 correspond
à **Lille**. Les points d'une station partagent la même commune tant que
le référentiel et sa numérotation ne changent pas.

- `greatest(debut, date_ouverture_pdc)` retient la plus tardive des deux
  dates. On la soustrait à `fin` et on ajoute 1 pour compter les deux bornes :
  **91 jours actifs** au T2 2024.
- Le profil 51 donne le sous-type **Supermarché**. Les seuils de site
  (30, 65, 85) sont distincts des seuils de puissance.
- La puissance maximale détermine deux références, modulées par `tirage` :
  **17 kWh par session** et **7,6 kW effectifs** ici. Une borne de 22 kW
  ne délivre pas nécessairement sa puissance maximale pendant toute la charge.

## 7. `energie`, `sessions`, `durees` : calculer dans l'ordre des dépendances

| CTE | Calcul pour le point suivi | Résultat |
|---|---|---:|
| `energie` | 91 jours × 18,54 kWh/jour | 1 687,14 kWh |
| `sessions` | `round(1687.14 / 17)` avec un minimum de 1 | 99 sessions |
| `durees` | `ceil(60 × 1687.14 / 99 / 7.6)` | 135 min/session |

`round` arrondit au plus proche ; `ceil` à l'entier supérieur. Diviser des
kWh par des kW donne des heures, d'où le facteur 60 pour les minutes.
Le calcul utilise l'énergie **après** correction éventuelle.

## 8. `SELECT` final : que voit le consommateur du flux ?

La projection conserve les mesures retournées et masque les variables de
travail (`profil`, `tirage`, `correction`, etc.). Il n'y a pas de colonne
`ACTION_ECUBE`. Pour notre exemple :

- `trimestre` : `2024-T2` ; `anciennete` : **27 mois révolus** à fin juin.
- `nom_station` : `ETotem - Supermarché - Lille 0000002`. Le profil détermine
  le type de site et le paiement ; la puissance détermine le segment `lent`
  (< 50 kW), `Rapide` (50 à moins de 150 kW) ou `Ultra_Rapide` (≥ 150 kW).
- Les suffixes `'lat'` et `'lon'` décalent séparément les coordonnées du
  centre de la commune d'environ ±0,01 degré. Ce ne sont pas des adresses
  vérifiées. `'bdt'` sélectionne environ 20 % des stations.
- `part_ve` : `0,0210 + 1 × 0,0020 = 0,0230`, soit **2,30 %**. La progression
  est de 0,2 point par trimestre depuis le T1 2024.
- Disponibilité simulée : `0,95 + (9749 % 500) / 10000 = 0,9749`, soit **97,49 %**.
- Utilisation : `99 × 135 / (91 × 1440) ≈ 0,1020`, soit **10,20 %** du temps
  actif. La disponibilité n'est pas le dénominateur. Le compteur est exposé
  dans `nb_de_jours_avec_donnees_valides_pdc` : dans la simulation, tout jour
  actif est supposé valide, faute de données journalières.
- Sessions par jour : `99 / 91 ≈ 1,09`.

## Rejouer l'exemple sans modifier les tables

Dans DuckDB, comparer le brut et le retour :

```sql
select r.id_pdc, r.millesime,
       md5_number_lower(r.id_pdc || r.millesime || 'correction') % 100 as correction,
       r.prix_moyen_de_vente as prix_brut, e.prix_moyen_de_vente as prix_ecube,
       e.id_station, e.nombre_total_de_sessions_pdc, e.energie_delivree_totale_pdc
from main.raw_pdc_public r
join main.retour_ecube_enrichi e using (id_pdc, millesime)
where r.id_pdc = 'FRETOE000005' and r.millesime = '2024T2';
```

### Travaux pratiques : suivre le prix de 0,34 à 0,31 €

Ferme la console DuckDB pour libérer le fichier de base. Exécute les commandes
suivantes **dans le terminal, depuis la racine du dépôt**. `uv run` utilise
l'environnement du projet. `--project-dir` indique où sont les modèles et
`--profiles-dir` où trouver les paramètres de connexion. Le chemin vers la
base est relatif au répertoire courant.

**1. Compiler sans reconstruire la table.** `-s` signifie « sélectionner ».
Le `+` à gauche du nom inclut ses dépendances en amont.

```sh
uv run dbt compile --project-dir dbt_automatedv --profiles-dir dbt_automatedv -s +retour_ecube_enrichi
```

Ouvre `dbt_automatedv/target/compiled/dbt_automatedv/models/enrichment/ecube/retour_ecube_enrichi.sql`.
Cherche `__dbt__cte__int_ecube_inventaire`, puis `__dbt__cte__int_ecube_mesures`.
Les deux définitions sont maintenant dans le même SQL. Ne modifie pas ce
fichier généré : dbt le réécrit à la compilation.

**2. Interroger les étapes sans les matérialiser.** `dbt show --inline`
compile puis exécute la requête fournie. C'est elle qui consomme le modèle
éphémère. Les deux commandes ne diffèrent que par le nom passé à `ref`.

```sh
uv run dbt show --project-dir dbt_automatedv --profiles-dir dbt_automatedv \
  --inline "select id_pdc, prix_moyen_de_vente from {{ ref('int_ecube_inventaire') }} where id_pdc = 'FRETOE000005' and millesime = '2024T2'"

uv run dbt show --project-dir dbt_automatedv --profiles-dir dbt_automatedv \
  --inline "select id_pdc, prix_moyen_de_vente from {{ ref('int_ecube_mesures') }} where id_pdc = 'FRETOE000005' and millesime = '2024T2'"
```

Résultats attendus : **0,34** dans l'inventaire, **0,31** dans les mesures.
`ref('ecarts')` ne fonctionnerait pas : `ecarts` est une CTE interne aux
mesures et non un modèle. **Garder le filtre de trimestre à la fin** :
appliqué dans `brut`, il masquerait le T1 à la fonction fenêtre et changerait
le premier trimestre observé.

**3. Reconstruire et tester.** À la différence de `compile`, `build` met ici
à jour la table dans DuckDB et lance les tests associés.

```sh
uv run dbt build --project-dir dbt_automatedv --profiles-dir dbt_automatedv -s +retour_ecube_enrichi
```

## Comment sait-on que le résultat est correct ?

L'analyse statique ne peut pas savoir qu'un trimestre contient un doublon.
Un **test de données** vérifie les lignes réellement produites. Ici chaque
test est une requête SQL qui cherche **ce qui ne devrait pas exister** :
zéro ligne retournée signifie que le test passe.

| Test | Exemple de résultat qui ferait échouer le test |
|---|---|
| [Écarts](../../../tests/ecube_ecarts.sql) | Deux lignes pour le même point au même trimestre, ou trop de corrections. |
| [Identifiants](../../../tests/ecube_identifiants.sql) | Un identifiant ajouté existe dans le brut d'un autre trimestre. |
| [Cohérence](../../../tests/ecube_coherence.sql) | L'énergie totale ne correspond pas aux kWh par jour multipliés par les jours actifs. |

L'[ingestion](../../../../src/ingest.py) extrait un millésime `AAAATn` du nom
de fichier. Les 12 valeurs observées vont de `2024T1` à `2026T4` sans tiret.
`replace` est donc correct pour ce contrat. Accepter aussi `2026-T2` sans
normalisation en amont changerait le texte haché et pourrait produire
`2026--T2`. Mieux vaut détecter un écart au contrat que le masquer.

Les formats contrôlés sont propres au POC, pas une validation générale des
identifiants AFIREV. Les règles de proportion s'appliquent au jeu complet,
pas à un extrait de quelques lignes.

Le fichier [ecube.yml](ecube.yml) est un dictionnaire de données au format
YAML : les noms relient les descriptions aux modèles et aux 31 colonnes du
retour. Une description explique une règle ; elle ne la fait pas respecter.
Ce sont les tests qui contrôlent les valeurs.

### Choix métier à retenir

- **Ouverture.** `debut_premier_trimestre` signifie « début du premier trimestre
  observé », pas « date de première recharge ». Sur 68 974 PDC du jeu initial,
  25 827 ouvrent après le premier jour de
  leur premier trimestre, aucun après sa fin. Un point ouvert en mai peut
  figurer au T2 ; les jours précédant son ouverture ne sont pas comptés.
  Antidater systématiquement l'ouverture supprimerait les trimestres partiels.
  La règle serait à revoir si le flux devenait une photographie au premier jour.
- **Ancienneté.** `anciennete` reste en mois révolus à la fin du trimestre,
  comme indiqué dans le dictionnaire.
- **Géographie.** Conserver les douze communes pour le POC. Si le référentiel
  doit évoluer, utiliser un seed avec une affectation station–commune stable :
  changer le nombre de communes ou leur ordre peut aujourd'hui déplacer
  rétroactivement des stations.

### Pourquoi le staging ne précède-t-il pas l'inventaire ?

Le fichier public contient déjà `ID_PDC`. Le lien direct du brut vers
l'inventaire représente le fichier transmis au partenaire.
Si un jour le fichier envoyé est préparé par un modèle dédié,
c'est cette préparation que le retour devrait référencer.

C'est précisément le cas du [flux privé](retour_ecube_prive_enrichi.md) :
il n'a pas d'identifiant de station dans le CSV. Son staging construit cette clé.
