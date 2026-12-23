{{ config(materialized='ephemeral', static_analysis='baseline') }}

with brut as (
    select id_pdc, taux_de_succes_de_charge, kwh_distribue_par_jour, prix_moyen_de_vente,
           millesime, operateur, fichier_source
    from {{ source('raw', 'raw_pdc_public') }}
)
select * from brut
union all
-- Plage réservée au POC : un PDC supplémentaire stable sur tout l'historique.
select left(id_pdc, 6) || '8' || substr(id_pdc, 7), null, null, null,
       millesime, operateur, null
from brut
where md5_number_lower(id_pdc || 'ajout') % 100 < 8
