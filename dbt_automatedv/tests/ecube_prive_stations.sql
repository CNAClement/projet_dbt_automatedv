with staging as (
    select * from {{ ref('stg_pdc_prive') }}
),
retour as (
    select * from {{ ref('retour_ecube_prive_enrichi') }}
)
select e.id_station, e.millesime
from retour e
left join staging s using (id_station, millesime)
where (
    e.id_station = {{ id_station_xy('e.latitude', 'e.longitude') }}
    and length(e.id_station) <= 40
    and e.latitude between -90 and 90 and e.longitude between -180 and 180
    and regexp_full_match(e.millesime, '[0-9]{4}T[1-4]')
    and length(e.nom_region) between 1 and 40
    and length(e.nom_departement) between 1 and 40
    and e.part_ve between 0 and 1 and e.parc_bdt is not null
    and e.puissance_moyenne_sta > 0
    and e.segment_puissance_sta = case when e.puissance_moyenne_sta < 50 then 'lent'
        when e.puissance_moyenne_sta < 150 then 'Rapide' else 'Ultra_Rapide' end
    and case when e.fichier_source is null
        then e.id_station not in (select id_station from staging)
        else e.puissance_moyenne_sta = s.puissance and e.fichier_source = s.fichier_source end
) is not true
