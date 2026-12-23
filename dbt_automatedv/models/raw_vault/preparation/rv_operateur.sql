with operateurs as (
    select distinct operateur_hk, nom_operateur, load_datetime, record_source from {{ ref('rv_station') }}
    union
    select distinct operateur_hk, nom_operateur, load_datetime, record_source from {{ ref('rv_pdc') }}
)
select *, nom_operateur as id_operateur, {{ automate_dv.hash(['nom_operateur'], 'hashdiff', true) }}
from operateurs
