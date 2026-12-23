with brut as (
    select millesime, fichier_source,
        "Latitude et Longitude"[1]::decimal(11,9) as latitude,
        "Latitude et Longitude"[2]::decimal(11,9) as longitude,
        len("Latitude et Longitude") as dimension
    from {{ source('raw', 'raw_pdc_prive') }}
)
select s.id_station, millesime
from brut
full join {{ ref('stg_pdc_prive') }} s using (millesime, fichier_source, latitude, longitude)
group by s.id_station, millesime
having count(*) <> 1 or s.id_station is null or count(dimension) <> 1 or min(dimension) <> 2
