with rattachements as (
    select e.id_pdc, e.pdc_hk, r.id_station, r.station_hk, e.operateur, e.code_commune,
        e.load_datetime, e.record_source
    from ({{ lot_vault('hstg_retour_ecube_enrichi') }}) e
    join {{ ref('ref_simule_factice_stations') }} r on e.id_station = r.id_station_public
)
select *,
    {{ automate_dv.hash('operateur', 'operateur_hk') }},
    {{ automate_dv.hash('code_commune', 'commune_hk') }},
    {{ automate_dv.hash(['id_pdc', 'id_station'], 'pdc_station_hk') }},
    {{ automate_dv.hash(['id_station', 'operateur'], 'station_operateur_hk') }},
    {{ automate_dv.hash(['id_station', 'code_commune'], 'station_commune_hk') }}
from rattachements
