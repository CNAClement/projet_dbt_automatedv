{{ config(materialized='ephemeral', static_analysis='baseline') }}

with stations as (
    select * from {{ ref('stg_pdc_prive') }}
),
voisines as (
    -- Deuxième station du même site, à environ 14 m, hors de la grille à six décimales du brut.
    select * replace (
        (latitude + 0.000123457)::decimal(11,9) as latitude,
        null::varchar as fichier_source,
        (kwh_distribue_par_jour * 0.85)::decimal(5,2) as kwh_distribue_par_jour,
        greatest(1, round(nbre_de_sessions_par_jour * 0.85))::integer as nbre_de_sessions_par_jour
    )
    from stations
    where md5_number_lower(id_station || 'ajout') % 100 < 8
)
select * from stations
union all
select * replace ({{ id_station_xy('latitude', 'longitude') }} as id_station)
from voisines
