{{ config(materialized='ephemeral', static_analysis='baseline') }}

with ecarts as (
    select *,
        case when fichier_source is not null
             then (md5_number_lower(id_station || millesime || 'correction') % 100)::integer
        end as correction
    from {{ ref('int_ecube_prive_inventaire') }}
)
select * exclude (correction) replace (
    ({{ succes_corrige('taux_de_success_de_charge') }})::decimal(4,2) as taux_de_success_de_charge,
    ({{ energie_corrigee() }})::decimal(5,2) as kwh_distribue_par_jour,
    ({{ prix_corrige() }})::decimal(3,2) as prix_moyen_de_vente
)
from ecarts
