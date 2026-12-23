{% macro id_station_xy(latitude, longitude) -%}
    cast(rtrim(rtrim(cast({{ latitude }} as varchar), '0'), '.') || '-' ||
         rtrim(rtrim(cast({{ longitude }} as varchar), '0'), '.') as varchar(40))
{%- endmacro %}

{% macro segment_puissance(puissance) -%}
    case when {{ puissance }} < 50 then 'lent'
         when {{ puissance }} < 150 then 'Rapide'
         when {{ puissance }} >= 150 then 'Ultra_Rapide' end
{%- endmacro %}

{% macro attributs_ecube(debut) -%}
    (part_initiale + date_diff('quarter', date '2024-01-01', {{ debut }}) * 0.0020)::decimal(5,4) as part_ve,
    md5_number_lower(id_station || 'bdt') % 100 < 20 as parc_bdt
{%- endmacro %}

{% macro succes_corrige(taux) -%}
    case when correction < 6 then {{ taux }} +
        case when {{ taux }} > 96 then -1.25 else 1.25 end
        else {{ taux }} end
{%- endmacro %}

{% macro energie_corrigee() -%}
    case when correction between 6 and 11 then kwh_distribue_par_jour *
        case when correction < 9 then 0.92 else 1.08 end
        else kwh_distribue_par_jour end
{%- endmacro %}

{% macro prix_corrige() -%}
    case when correction between 12 and 17 then prix_moyen_de_vente +
        case when correction < 15 then -0.03 else 0.03 end
        else prix_moyen_de_vente end
{%- endmacro %}
