{{ config(materialized='table', static_analysis='baseline') }}

with activite as (
    select *,
        fin - greatest(debut, date_ouverture_pdc) + 1 as jours,
        case when profil < 30 then 'Parking public' when profil < 65 then 'Supermarché'
             when profil < 85 then 'Centre commercial' else 'Station-service' end as sous_type_de_site,
        case puissance when 22 then 17 when 50 then 25 when 150 then 34 else 42 end
            * (0.85 + (tirage % 31) / 100.0) as kwh_session,
        case puissance when 22 then 8 when 50 then 32 when 150 then 72 else 105 end
            * (0.90 + (tirage % 21) / 100.0) as puissance_effective
    from {{ ref('int_ecube_mesures') }}
    join (
        select *, row_number() over (order by code_commune) - 1 as numero,
               count(*) over () as nb_communes
        from {{ ref('int_ecube_communes') }}
    ) villes on md5_number_lower(id_station || 'ville') % nb_communes = numero
),
energie as (
    select *, (jours * kwh_distribue_par_jour)::decimal(8,2) as energie_delivree_totale_pdc
    from activite
),
sessions as (
    select *, greatest(1, round(energie_delivree_totale_pdc / kwh_session))::integer
        as nombre_total_de_sessions_pdc
    from energie
),
durees as (
    select *, ceil(60 * energie_delivree_totale_pdc / nombre_total_de_sessions_pdc
                   / puissance_effective)::integer as duree_moyenne_pdc_en_min
    from sessions
)
select
    id_pdc, taux_de_succes_de_charge, kwh_distribue_par_jour, prix_moyen_de_vente,
    millesime, operateur, fichier_source,
    replace(millesime, 'T', '-T') as trimestre,
    id_station,
    operateur || ' - ' || sous_type_de_site || ' - ' || nom_commune || ' ' ||
        right(id_station, 7) as nom_station,
    date_ouverture_pdc,
    (date_diff('month', date_ouverture_pdc, fin)
        - case when day(date_ouverture_pdc) > day(fin) then 1 else 0 end)::integer as anciennete,
    case when profil < 30 then 'Badge ou application' else 'Carte bancaire' end as moyen_de_paiement_pdc,
    {{ segment_puissance('puissance') }} as segment_puissance_pdc,
    puissance::decimal(8,2) as puissance_max_pdc,
    nom_region, nom_departement, code_commune, nom_commune,
    (lat + cast(md5_number_lower(id_station || 'lat') % 20000000 as integer) / 1e9 - 0.01)::decimal(11,9) as latitude_pdc,
    (lon + cast(md5_number_lower(id_station || 'lon') % 20000000 as integer) / 1e9 - 0.01)::decimal(11,9) as longitude_pdc,
    case when profil < 30 then 'Stationnement'
         when profil < 65 then 'Grande Distribution / Retail Alimentaire'
         when profil < 85 then 'Commerce' else 'Distribution de carburants' end as type_de_site,
    sous_type_de_site,
    {{ attributs_ecube('debut') }},
    (0.95 + (tirage % 500) / 10000.0)::decimal(6,4) as taux_de_dispo_moyen_pdc,
    (nombre_total_de_sessions_pdc * duree_moyenne_pdc_en_min / (jours * 1440.0))::decimal(6,4)
        as taux_dutilisation_moyen_pdc,
    duree_moyenne_pdc_en_min, nombre_total_de_sessions_pdc,
    jours::integer as nb_de_jours_avec_donnees_valides_pdc,
    (nombre_total_de_sessions_pdc / jours)::decimal(5,2) as nombre_de_sessions_pdc_par_jour_moyenne,
    energie_delivree_totale_pdc
from durees
