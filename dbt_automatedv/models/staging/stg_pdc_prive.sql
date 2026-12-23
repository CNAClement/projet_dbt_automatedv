{{ config(materialized='table') }}

with coordonnees as (
    select * exclude ("Latitude et Longitude"),
        "Latitude et Longitude"[1]::decimal(11,9) as latitude,
        "Latitude et Longitude"[2]::decimal(11,9) as longitude
    from {{ source('raw', 'raw_pdc_prive') }}
)
select {{ id_station_xy('latitude', 'longitude') }} as id_station, *
from coordonnees
