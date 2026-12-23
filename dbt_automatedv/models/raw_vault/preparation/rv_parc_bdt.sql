select station_hk, parc_bdt_sta, load_datetime, record_source,
    {{ automate_dv.hash(['parc_bdt_sta'], 'hashdiff', true) }}
from {{ ref('rv_station') }}
where parc_bdt_sta is not null
