{% macro generate_hashed_stage() %}
    {% set metadata = var('hashed_staging').get(model.name) %}
    {% if not metadata or not metadata.get('source_model') or not metadata.get('hashed_columns') %}
        {{ exceptions.raise_compiler_error("Configuration vars.hashed_staging incomplète pour " ~ model.name) }}
    {% endif %}

    {{ automate_dv.stage(
        include_source_columns=true,
        source_model=metadata['source_model'],
        derived_columns=metadata.get('derived_columns', {'RECORD_SOURCE': 'FICHIER_SOURCE'}),
        hashed_columns=metadata['hashed_columns'],
        null_columns=metadata.get('null_columns'),
        ranked_columns=metadata.get('ranked_columns')
    ) }}
{% endmacro %}

{% macro duckdb__get_escape_characters() %}
    {% do return(('"', '"')) %}
{% endmacro %}

{% macro duckdb__hash_alg_md5() %}
    {% do return('from_hex(md5([HASH_STRING_PLACEHOLDER]))') %}
{% endmacro %}
