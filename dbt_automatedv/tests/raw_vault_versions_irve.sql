{% for entite in ['pdc', 'station'] %}
    {% for numero, empreinte in [(1, 'statique_hashdiff'), (2, 'dynamique_hashdiff')] %}
    {% set sat = 'srv_irve_' ~ entite ~ '_' ~ numero %}
    select '{{ sat }}' as satellite, {{ entite }}_hk as cle, load_datetime
    from (
        select {{ entite }}_hk, load_datetime, {{ empreinte }},
            lag(load_datetime) over historique as date_precedente,
            lag({{ empreinte }}) over historique as empreinte_precedente
        from {{ ref(sat) }}
        window historique as (
            partition by {{ entite }}_hk{% if numero == 2 %}, millesime{% endif %}
            order by load_datetime
        )
    ) versions
    where load_datetime is null or {{ empreinte }} is null
        or load_datetime = date_precedente or {{ empreinte }} = empreinte_precedente
    {% if not loop.last or entite == 'pdc' %}union all{% endif %}
    {% endfor %}
{% endfor %}
