{{ config(full_refresh=false) }}

-- POC uniquement : apparier par rang les groupes publics et les stations privées libres.
with groupes as (
    select distinct id_station as id_station_public
    from ({{ lot_vault('hstg_retour_ecube_enrichi') }}) e
    where id_station is not null
),
nouveaux as (
    select id_station_public, row_number() over (order by id_station_public) as rang
    from groupes
    {% if is_incremental() %}
    anti join {{ this }} using (id_station_public)
    {% endif %}
),
disponibles as (
    select id_station, station_hk, row_number() over (order by id_station) as rang
    from {{ ref('hrv_irve_station') }}
    {% if is_incremental() %}
    anti join {{ this }} using (station_hk)
    {% endif %}
)
select id_station_public, id_station,
    coalesce(station_hk, error('Référentiel simulé : nombre de stations privées insuffisant')) as station_hk
from nouveaux left join disponibles using (rang)
