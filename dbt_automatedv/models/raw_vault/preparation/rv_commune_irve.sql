with communes as (
    select distinct code_commune as code_insee_de_la_commune, part_ve, millesime, load_datetime, record_source
    from ({{ lot_vault('hstg_retour_ecube_enrichi') }}) s
)
select *, {{ automate_dv.hash('code_insee_de_la_commune', 'commune_hk') }},
    {{ automate_dv.hash(['part_ve'], 'hashdiff', true) }}
from communes
