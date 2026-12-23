with observations as (
    {% for nom in ['hstg_pdc_public', 'hstg_retour_ecube_enrichi'] %}
    select pdc_hk, id_pdc, load_datetime, record_source, millesime, fichier_source,
        operateur as nom_operateur,
        prix_moyen_de_vente::decimal(6,4) as prix_moyen_pdc,
        (taux_de_succes_de_charge / 100)::decimal(6,4) as taux_de_succes_de_charge_pdc,
        kwh_distribue_par_jour as energie_moyenne_delivree_par_jour_pdc
        {% if loop.last %},
        latitude_pdc, longitude_pdc, date_ouverture_pdc, moyen_de_paiement_pdc,
        puissance_max_pdc, segment_puissance_pdc, taux_de_dispo_moyen_pdc,
        taux_dutilisation_moyen_pdc, duree_moyenne_pdc_en_min,
        nombre_total_de_sessions_pdc as nb_total_de_sessions_pdc,
        nb_de_jours_avec_donnees_valides_pdc,
        nombre_de_sessions_pdc_par_jour_moyenne as nombre_de_sessions_pdc_par_jour_moyen,
        energie_delivree_totale_pdc
        {% endif %}
    from ({{ lot_vault(nom) }}) s
    {% if not loop.last %}union all by name{% endif %}
    {% endfor %}
),
descriptif as (
    select * replace (
        {% for col in var('satellites_irve')['pdc_1'] if col != 'nom_operateur' %}
        last_value({{ col }} ignore nulls) over historique as {{ col }}{{ ',' if not loop.last }}
        {% endfor %}
    )
    from observations
    window historique as (partition by pdc_hk order by load_datetime)
)
select *,
    {{ automate_dv.hash('nom_operateur', 'operateur_hk') }},
    {{ automate_dv.hash(var('satellites_irve')['pdc_1'], 'statique_hashdiff', true) }},
    {{ automate_dv.hash(var('satellites_irve')['pdc_2'], 'dynamique_hashdiff', true) }}
from descriptif
