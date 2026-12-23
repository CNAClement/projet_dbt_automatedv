{% macro profil_pdc(relation) %}
-- Le suffixe numérique du jeu de démonstration regroupe quatre prises par station.
with stations as (
    select *,
        left(id_pdc, 5) || 'P' ||
            lpad(cast(1 + (cast(substr(id_pdc, 7) as integer) - 1) // 4 as varchar), 7, '0') as id_station,
        make_date(cast(left(millesime, 4) as integer),
                  3 * cast(right(millesime, 1) as integer) - 2, 1) as debut
    from {{ relation }}
),
profils as (
    select *,
        cast(md5_number_lower(id_station) % 100 as integer) as profil,
        cast(md5_number_lower(id_pdc || millesime) % 10000 as integer) as tirage,
        cast(md5_number_lower(id_pdc || 'frequentation') % 100 as integer) as demande
    from stations
),
bornes as (
    select *,
        case when profil < 55 then 22 when profil < 80 then 50
             when profil < 95 then 150 else 300 end as puissance,
        case when profil < 55 then 0.32 when profil < 80 then 0.43
             when profil < 95 then 0.54 else 0.59 end as tarif,
        case when profil < 55 then 48 when profil < 80 then 95
             when profil < 95 then 175 else 235 end as volume
    from profils
)
select *,
    cast(92 + demande * 0.04 + (tirage % 100) * 0.035 as decimal(4,2)) as succes_simule,
    cast(volume * (0.10 + 0.90 * power(demande / 100.0, 2))
         * (0.90 + tirage / 50000.0)
         * case quarter(debut) when 1 then 1.08 when 3 then 1.12 else 1 end
         as decimal(5,2)) as kwh_simule,
    cast(tarif + (profil % 9 - 4) * 0.01 + (year(debut) - 2024) * 0.01
         as decimal(3,2)) as prix_simule
from bornes
{% endmacro %}
