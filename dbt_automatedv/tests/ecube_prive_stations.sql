with staging as (
    select * from {{ ref('stg_pdc_prive') }}
),
retour as (
    select *, make_date(left(millesime, 4)::integer, right(millesime, 1)::integer * 3, 1) as dernier_mois
    from {{ ref('retour_ecube_prive_enrichi') }}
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
    and e.prix_moyen_sta = e.prix_moyen_de_vente
    and e.taux_de_dispo_moyen_sta between 0 and 1
    and e.taux_de_dispo_moyen_sta * 100 = e.taux_de_disponibilite
    and e.nombre_de_sessions_sta_par_jour_moyen = e.nbre_de_sessions_par_jour
    and e.nb_de_jours_avec_donnees_valides_sta between 1 and 92
    and e.nb_de_jours_avec_donnees_valides_sta = last_day(e.dernier_mois)
        - greatest(e.date_de_mise_en_service, (e.dernier_mois - interval '2 months')::date) + 1
    and e.segment_puissance_sta = case when e.puissance_moyenne_sta < 50 then 'lent'
        when e.puissance_moyenne_sta < 150 then 'Rapide' else 'Ultra_Rapide' end
    and case when e.fichier_source is null
        then e.id_station not in (select id_station from staging)
        else e.puissance_moyenne_sta = s.puissance and e.fichier_source = s.fichier_source end
) is not true
