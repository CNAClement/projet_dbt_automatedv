{{ config(materialized='table', static_analysis='baseline') }}

with stations as (
    select *, make_date(left(millesime, 4)::integer, right(millesime, 1)::integer * 3 - 2, 1) as debut
    from {{ ref('int_ecube_prive_mesures') }}
)
select
    stations.* exclude (debut, puissance),
    nom_region, nom_departement,
    {{ attributs_ecube('debut') }},
    {{ segment_puissance('puissance') }} as segment_puissance_sta,
    puissance::decimal(8,2) as puissance_moyenne_sta
from stations
left join {{ ref('int_ecube_communes') }} communes
    on stations.adresse_postale_ville = communes.nom_commune
