{{ config(materialized='ephemeral', static_analysis='baseline') }}

with profils as (
    {{ profil_pdc(ref('int_ecube_inventaire')) }}
),
ecarts as (
    select *,
        cast(md5_number_lower(id_pdc || millesime || 'correction') % 100 as integer) as correction,
        min(debut) over (partition by id_pdc) as debut_premier_trimestre,
        cast(debut + interval '3 months' - interval '1 day' as date) as fin
    from profils
)
select id_pdc, millesime, operateur, fichier_source, id_station, debut, fin,
    puissance, profil, tirage,
    case when fichier_source is null then succes_simule
         else {{ succes_corrige('taux_de_succes_de_charge') }} end::decimal(4,2) as taux_de_succes_de_charge,
    case when fichier_source is null then kwh_simule
         else {{ energie_corrigee() }} end::decimal(5,2) as kwh_distribue_par_jour,
    case when fichier_source is null then prix_simule
         else {{ prix_corrige() }} end::decimal(3,2) as prix_moyen_de_vente,
    debut_premier_trimestre + case when debut_premier_trimestre = date '2024-01-01'
        then -cast(md5_number_lower(id_pdc || 'age') % 1460 as integer)
        else cast(md5_number_lower(id_pdc || 'age') % 75 as integer)
    end as date_ouverture_pdc
from ecarts
