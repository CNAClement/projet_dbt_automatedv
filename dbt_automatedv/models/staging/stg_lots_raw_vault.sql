{{ config(materialized='incremental', incremental_strategy='append', full_refresh=false, static_analysis='baseline') }}

with lots as (
    {% for nom in var('hashed_staging') %}
        {% set ecube = nom.startswith('hstg_retour_ecube') %}
        select '{{ nom }}' as flux,
            {{ periode_vault(nom) }} as periode,
            record_source,
            {% if ecube %}
            bit_xor(hash(s)) as signature_lot
            {% else %}
            null::ubigint as signature_lot
            {% endif %}
        from {{ ref(nom) }} s
        {% if ecube and not var('inclure_ecube') %}where false{% endif %}
        group by all
        {% if not loop.last %}union all{% endif %}
    {% endfor %}
),
nouveaux as (
    select * from lots
    {% if is_incremental() %}
    anti join (
        select * from {{ this }}
        qualify row_number() over (partition by flux, periode, record_source order by load_datetime desc) = 1
    ) precedent
    on lots.flux = precedent.flux and lots.periode = precedent.periode
        and lots.record_source = precedent.record_source
        and lots.signature_lot is not distinct from precedent.signature_lot
    {% endif %}
)
-- Un même build peut découvrir plusieurs millésimes : collecte avant retour.
select *, timezone('UTC', current_timestamp) + row_number() over (
    order by starts_with(flux, 'hstg_retour_ecube'), periode, flux, record_source
) * interval '1 microsecond' as load_datetime
from nouveaux
