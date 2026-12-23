{% macro normaliser_banatic(relation) %}
    select
    {% for column in adapter.get_columns_in_relation(relation) %}
        {% set name = column.name | lower | replace('é', 'e') | replace('ô', 'o') | replace('à', 'a') | replace("'", "_") %}
        {{ adapter.quote(column.name) }} as {{ adapter.quote(dbt_utils.slugify(name)) }}{{ "," if not loop.last }}
    {% else %}
        *
    {% endfor %}
    from {{ relation }}
{% endmacro %}
