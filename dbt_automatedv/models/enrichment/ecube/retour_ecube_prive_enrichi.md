# Ecube privé : passer des coordonnées à une station identifiable

## 1. Avant de coder : que représente une ligne ?

Le **grain** est ce que représente une ligne. Une **clé** est la ou les
colonnes qui permettent de trouver cette ligne sans ambiguïté.

Imagine une station avec quatre prises suivie pendant deux trimestres. Si
chaque prise est présente à chaque trimestre, le flux public contient huit
lignes. Le privé, lui, décrit la station dans son ensemble : deux lignes.
On ne peut donc ni compter les stations en comptant les prises, ni additionner
les deux flux comme s'ils décrivaient les mêmes objets.

| Flux | Objet | Clé d'une observation trimestrielle |
|---|---|---|
| Public | Point de charge | `(ID_PDC, MILLESIME)` |
| Privé | Station | `(ID_STATION, MILLESIME)` |

La même station doit garder son identifiant entre deux trimestres. Le
millésime fait donc partie de la clé de l'observation mais pas de l'identifiant
de la station. Le `ID_STATION` du public est construit selon une autre
convention : **ne pas joindre les deux flux sur ce seul nom de colonne**.

## 2. Pourquoi un staging ici et pas dans le public ?

Un **staging** est une étape de préparation des données. On y rend la source
utilisable avant d'appliquer les règles du partenaire. Son existence n'est
pas une obligation dbt : elle répond ici à une information manquante.

```text
Public : raw_pdc_public → int_ecube_inventaire → int_ecube_mesures → retour_ecube_enrichi

Privé  : raw_pdc_prive                     source existante chargée depuis les CSV
              │ source('raw', 'raw_pdc_prive')
              ▼
         stg_pdc_prive                     table préparée avec ID_STATION
              │ ref('stg_pdc_prive')
              ▼
         int_ecube_prive_inventaire        éphémère : ajouter des stations
              │ ref('int_ecube_prive_inventaire')
              ▼
         int_ecube_prive_mesures           éphémère : corriger les mesures
              │ ref('int_ecube_prive_mesures')
              ▼
         retour_ecube_prive_enrichi        table enrichie ← int_ecube_communes
```

`source()` désigne une entrée externe à dbt. `ref()` désigne un modèle que
dbt sait construire. Le public a déjà `ID_PDC` : son inventaire peut donc
lire la source directement. Le privé ne contient que les coordonnées.
Calculer sa clé **avant** les ajouts permet de comparer la station transmise
et le retour Ecube, puis de réutiliser la même clé en aval.

Le [staging privé](../../staging/stg_pdc_prive.sql) est une **table**, contrairement
aux vues de staging par défaut du projet. On peut l'interroger directement.
Les deux modèles intermédiaires sont `ephemeral` : dbt les insère dans le
SQL final sans créer de tables supplémentaires. Le [cours public](retour_ecube_enrichi.md)
explique la compilation et les matérialisations.

## 3. Construire la clé pas à pas

Dans le premier [CSV Clem](../../../../jeux_de_donnees/IRVE/traité/pdc_prive/2024T1_Clem.csv),
la colonne `Latitude et Longitude` contient `[50.646127,3.048816]`. À l'ingestion
DuckDB la lit comme un tableau de nombres, pas comme deux colonnes.

1. `* exclude ("Latitude et Longitude")` conserve les autres champs.
2. Dans DuckDB, `[1]` désigne le premier élément (latitude), `[2]` le second
   (longitude). `::decimal(11,9)` réserve neuf décimales : `50.646127000`
   et `3.048816000`. On conserve aussi la partie entière de la latitude.
3. La [macro `id_station_xy`](../../../macros/ecube.sql) convertit chaque nombre
   en texte, retire les zéros finaux de la partie décimale puis le point
   éventuel. `|| '-' ||` assemble les deux textes : `50.646127-3.048816`.
   Ainsi `7.48710500` et `7.487105` produisent la même clé.
4. Une longitude négative conserve son signe : `44.853079--0.575507`.
   Le premier tiret sépare les coordonnées, le second signifie « moins ».
   Pour les calculs géographiques, utiliser les colonnes numériques, pas
   un découpage du texte. DuckDB ne contraint pas la longueur de `VARCHAR(40)` :
   le [test des stations](../../../tests/ecube_prive_stations.sql) la contrôle.

**Limite métier :** les 38 102 couples de coordonnées du jeu initial sont
uniques par trimestre, contrairement aux adresses. Si deux stations partagent
la même position, cette clé ne suffit plus. Une correction GPS peut aussi
faire apparaître une nouvelle station. Il faudra alors un identifiant pérenne
de l'opérateur ou une correspondance métier. Le [test du staging](../../../tests/stg_pdc_prive_coordonnees.sql)
contrôle la taille du tableau, les coordonnées et l'unicité par période.

## 4. Ajouter puis corriger : deux opérations différentes

L'[inventaire](int_ecube_prive_inventaire.sql) conserve tout le staging.
Pour environ 8 % des stations, le hachage de `id_station || 'ajout'` choisit
une station voisine sur le même site. Le millésime ne participe pas au choix :
la voisine suit la même histoire que la station d'origine.

On décale la latitude de `0,000123457°` (environ 14 m) puis on **recalcule**
la clé. Les coordonnées initiales ont au plus six décimales ; ce décalage
rend les ajouts distincts sur ce jeu. Un contrôle recherche aussi les
collisions avec tout l'historique. L'adresse, la date de mise en service
et la puissance sont reprises du site ; l'énergie et les sessions sont
réduites de 15 %, avec arrondi et au moins une session. `fichier_source`
est nul puisqu'aucun CSV ne contenait cette station.

Les [mesures](int_ecube_prive_mesures.sql) ne corrigent que les stations
transmises. Cette fois le hachage inclut le millésime : une mesure peut
être juste au T1 et corrigée au T2. Sur 100 catégories, 6 modifient le
succès (±1,25 point), 6 l'énergie (±8 %), 6 le prix (±0,03 €/kWh) et 82
ne changent rien. Une seule mesure change par ligne corrigée. La colonne
technique `correction` ne sort pas du modèle et aucun `UPDATE` ne touche le brut.

## 5. Enrichir sans changer de grain

Le [retour privé](retour_ecube_prive_enrichi.sql) joint la ville de l'adresse
au [référentiel partagé](int_ecube_communes.sql). Contrairement au public,
il ne tire pas la ville au hasard. `LEFT JOIN` conserve la station si la
commune manque ; les tests signalent alors les champs manquants. La jointure
par nom suffit aux huit villes privées du POC, pas aux homonymes nationaux.

| Attribut | Règle |
|---|---|
| `nom_region`, `nom_departement` | Libellés du référentiel, 40 caractères maximum chacun. |
| `part_ve` | Part communale initiale + 0,0020 par trimestre depuis 2024T1 ; `0,0210` signifie 2,10 %. |
| `parc_bdt` | Booléen stable par station, environ 20 % de valeurs vraies. |
| `puissance_moyenne_sta` | `PUISSANCE` renommée, en kW, `DECIMAL(8,2)`. Aucune moyenne supplémentaire. |
| `segment_puissance_sta` | `lent` sous 50 kW, `Rapide` de 50 à moins de 150 kW, `Ultra_Rapide` dès 150 kW. |

Le staging contient 19 colonnes. Le retour en contient 28 : neuf ajouts
et un renommage. `anciennete` reste en années dans le privé, pas en mois.
Quatre indicateurs sont exposés pour le mapping : `prix_moyen_sta` reprend
le prix corrigé (sans ajouter de précision réelle), `taux_de_dispo_moyen_sta`
convertit le taux initial en fraction, `nombre_de_sessions_sta_par_jour_moyen`
reprend la moyenne journalière, et `nb_de_jours_avec_donnees_valides_sta`
compte les jours actifs du trimestre, supposés valides faute de données
journalières.

**Pourquoi changer les CSV ?** `DECIMAL(4,2)` ne pouvait dépasser 99,99.
Élargir le [paramétrage](../../../../parm/pdc_prive.json) ne change pas les
anciennes valeurs. La migration du jeu de démonstration a remplacé les
99,99 kW des 84 CSV et du brut par 150, 200 ou 300 kW selon le reste de
la division par trois de la latitude en millionièmes de degré (0, 1 ou 2).
C'est un choix de simulation stable, pas un lien physique entre latitude
et puissance. Cette migration unique ne fait pas partie de `dbt build`.

## 6. Que mutualiser : modèle, macro ou test ?

- **Même jeu de données** : un modèle éphémère pour les communes, appelé
  avec `ref()`. Les deux retours dépendent du même référentiel.
- **Même calcul, colonnes différentes** : une [macro](../../../macros/ecube.sql)
  génère le `CASE` du segment. Le public lui passe la puissance maximale
  du point, le privé la moyenne de la station. Les règles de correction,
  de part VE et de parc BDT sont également communes.
- **Même contrôle, clés différentes** : les [tests publics](../../../tests/ecube_ecarts.sql)
  et [privés](../../../tests/ecube_prive_ecarts.sql) appellent le même
  [contrôle d'écarts](../../../macros/controle_ecarts_ecube.sql) avec `id_pdc`
  ou `id_station`. Le nom du champ de succès diffère aussi dans les CSV :
  `SUCCES` dans le public, `SUCCESS` dans le privé. Chaque test reste attaché
  à son propre flux. Zéro ligne retournée signifie que le test passe.

## 7. Travaux pratiques

Depuis la racine, console DuckDB fermée, construire le privé avec ses
dépendances (le `+` à gauche) et ses tests :

```sh
uv run dbt build --project-dir dbt_automatedv --profiles-dir dbt_automatedv -s +retour_ecube_prive_enrichi
```

Ensuite, dans DuckDB, retrouver la station de Lille et vérifier le renommage :

```sql
select s.id_station, s.latitude, s.longitude, s.puissance,
       e.puissance_moyenne_sta, e.segment_puissance_sta, e.part_ve
from main.stg_pdc_prive s
join main.retour_ecube_prive_enrichi e using (id_station, millesime)
where s.id_station = '50.646127-3.048816' and s.millesime = '2024T1';
```

Résultat attendu : 11 kW dans les deux colonnes, `lent`, part VE de 0,0210.
Pour distinguer les ajouts des corrections sans indicateur dans le flux :

```sql
select e.millesime, count(*) as lignes_retour,
       countif(s.id_station is null) as ajouts,
       countif(s.prix_moyen_de_vente <> e.prix_moyen_de_vente
            or s.kwh_distribue_par_jour <> e.kwh_distribue_par_jour
            or s.taux_de_success_de_charge <> e.taux_de_success_de_charge) as corrections
from main.retour_ecube_prive_enrichi e
left join main.stg_pdc_prive s using (id_station, millesime)
group by e.millesime order by e.millesime;
```
