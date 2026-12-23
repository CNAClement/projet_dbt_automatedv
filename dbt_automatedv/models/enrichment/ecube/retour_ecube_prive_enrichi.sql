{{ config(materialized='table', static_analysis='baseline') }}

with stations as (
    select *,
        make_date(left(millesime, 4)::integer, right(millesime, 1)::integer * 3 - 2, 1) as debut
    from {{ ref('int_ecube_prive_mesures') }}
)
select
    stations.* exclude (debut, puissance),
    nom_region, nom_departement,
    {{ attributs_ecube('debut') }},
    {{ segment_puissance('puissance') }} as segment_puissance_sta,
    puissance::decimal(8,2) as puissance_moyenne_sta,
    prix_moyen_de_vente::decimal(6,4) as prix_moyen_sta,
    (taux_de_disponibilite / 100)::decimal(6,4) as taux_de_dispo_moyen_sta,
    case when date_de_mise_en_service is not null then
        greatest(0, last_day(debut + interval '2 months')
            - greatest(debut, date_de_mise_en_service) + 1)
    end::integer as nb_de_jours_avec_donnees_valides_sta,
    nbre_de_sessions_par_jour::decimal(5,2) as nombre_de_sessions_sta_par_jour_moyen
from stations
left join {{ ref('int_ecube_communes') }} communes
    on stations.adresse_postale_ville = communes.nom_commune
