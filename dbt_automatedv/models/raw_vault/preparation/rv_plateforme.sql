select distinct plateforme_hk, nom_plateforme_bdt as id_plateforme, nom_plateforme_bdt, load_datetime, record_source,
    {{ automate_dv.hash(['nom_plateforme_bdt'], 'hashdiff', true) }}
from {{ ref('rv_station') }}
where plateforme_hk is not null
