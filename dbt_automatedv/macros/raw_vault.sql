{% macro periode_vault(nom) -%}
    {% if nom in ['hstg_metadonnees_region', 'hstg_metadonnees_intercommunalite'] %}
        ''::varchar
    {% else %}
        coalesce(millesime, '')
    {% endif %}
{%- endmacro %}

{% macro lot_vault(nom) %}
    select s.*, l.load_datetime
    from (select *, {{ periode_vault(nom) }} as periode from {{ ref(nom) }}) s
    join (
        select periode, record_source, max(load_datetime) as load_datetime
        from {{ ref('stg_lots_raw_vault') }}
        where flux = '{{ nom }}'
        group by periode, record_source
    ) l using (periode, record_source)
{% endmacro %}

{% macro hub_vault(pk, bk, sources) %}
    {{ automate_dv.hub(src_pk=pk, src_nk=bk, src_ldts='load_datetime',
                       src_source='record_source', source_model=sources) }}
{% endmacro %}

{% macro lien_vault(pk, fk, sources) %}
    {{ automate_dv.link(src_pk=pk, src_fk=fk, src_ldts='load_datetime',
                        src_source='record_source', source_model=sources) }}
{% endmacro %}

{% macro satellite_vault(pk, source, payload, hashdiff='hashdiff', extra=none) %}
    {{ automate_dv.sat(src_pk=pk, src_hashdiff=hashdiff, src_payload=payload,
                       src_extra_columns=extra, src_ldts='load_datetime',
                       src_source='record_source', source_model=source) }}
{% endmacro %}

{% macro mesures_vault(entite) %}
    {{ satellite_vault([entite ~ '_hk', 'millesime'], 'rv_' ~ entite,
                       var('satellites_irve')[entite ~ '_2'], 'dynamique_hashdiff') }}
{% endmacro %}

{% macro duckdb__type_binary(for_dbt_compare=false) %}BLOB{% endmacro %}

{% macro attributs_ld6(nom, bk) %}
    {% set colonnes = [] %}
    {% for c in adapter.get_columns_in_relation(ref(nom)) %}
        {% set col = c.name | lower %}
        {% if col not in [bk, 'record_source', 'fichier_source', 'action_departementale_personnes_agees']
              and not col.endswith('_hk') and not col.endswith('_hashdiff') %}
            {% do colonnes.append(col) %}
        {% endif %}
    {% endfor %}
    {{ return(colonnes) }}
{% endmacro %}

{% macro preparation_ld6(nom, bk, cible) %}
    {% set payload = attributs_ld6(nom, bk) %}
    select s.*,
        {% if bk != cible %}{{ bk }} as {{ cible }},{% endif %}
        {{ automate_dv.hash(payload, 'hashdiff', is_hashdiff=true) }}
    from ({{ lot_vault(nom) }}) s
{% endmacro %}

{% macro satellite_ld6(pk, nom, bk) %}
    {{ satellite_vault(pk, nom | replace('hstg_', 'rv_'), attributs_ld6(nom, bk)) }}
{% endmacro %}
