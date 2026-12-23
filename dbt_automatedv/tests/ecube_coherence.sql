with periodes as (
    select *, make_date(cast(left(millesime, 4) as integer),
                        cast(right(millesime, 1) as integer) * 3, 1) as dernier_mois
    from {{ ref('retour_ecube_enrichi') }}
),
activite as (
    select *, last_day(dernier_mois) - greatest(date_ouverture_pdc,
        cast(dernier_mois - interval '2 months' as date)) + 1 as jours
    from periodes
)
select id_pdc, millesime
from activite
where (
    jours > 0 and anciennete between 0 and 999
    and nb_de_jours_avec_donnees_valides_pdc = jours
    and left(id_station, 6) = left(id_pdc, 5) || 'P'
    and segment_puissance_pdc = case when puissance_max_pdc < 50 then 'lent'
        when puissance_max_pdc < 150 then 'Rapide' else 'Ultra_Rapide' end
    and taux_de_dispo_moyen_pdc between 0 and 1
    and taux_dutilisation_moyen_pdc between 0 and taux_de_dispo_moyen_pdc
    and energie_delivree_totale_pdc = kwh_distribue_par_jour * jours
    and nombre_de_sessions_pdc_par_jour_moyenne = round(nombre_total_de_sessions_pdc / jours, 2)
    and energie_delivree_totale_pdc * 60 <=
        puissance_max_pdc * duree_moyenne_pdc_en_min * nombre_total_de_sessions_pdc
) is not true
