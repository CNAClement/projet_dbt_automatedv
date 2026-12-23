with brut as (
    select id_pdc, millesime, fichier_source
    from {{ source('raw', 'raw_pdc_public') }}
),
retour as (
    select id_pdc, millesime, trimestre, fichier_source
    from {{ ref('retour_ecube_enrichi') }}
)
select id_pdc, millesime, 'source' as anomalie
from brut
where (regexp_full_match(millesime, '[0-9]{4}T[1-4]')
    and regexp_full_match(id_pdc, 'FR[A-Z0-9]{3}E[0-9]{6}')
    and fichier_source is not null) is not true
union all
select id_pdc, millesime, 'retour'
from retour
where (regexp_full_match(millesime, '[0-9]{4}T[1-4]')
    and trimestre = left(millesime, 4) || '-' || right(millesime, 2)
    and case when fichier_source is null
        then regexp_full_match(id_pdc, 'FR[A-Z0-9]{3}E8[0-9]{6}')
        else regexp_full_match(id_pdc, 'FR[A-Z0-9]{3}E[0-9]{6}') end) is not true
union all
select id_pdc, millesime, 'collision historique'
from retour
where fichier_source is null and id_pdc in (select id_pdc from brut)
