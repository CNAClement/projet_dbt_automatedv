with observations as (
    {% for nom in ['hstg_pdc_prive', 'hstg_retour_ecube_prive_enrichi'] %}
    select station_hk, id_station, load_datetime, record_source, millesime, fichier_source,
        operateur as nom_operateur, nom_plateforme as nom_plateforme_bdt,
        date_de_mise_en_service as date_mise_en_service_sta,
        adresse_postale_numero as adresse_numero, adresse_postale_rue as adresse_rue,
        adresse_postale_code_postal as adresse_code_postal, adresse_postale_ville as adresse_ville,
        latitude as latitude_sta, longitude as longitude_sta, anciennete as anciennete_sta,
        (taux_de_success_de_charge / 100)::decimal(6,4) as taux_de_succes_de_charge_sta,
        kwh_distribue_par_jour as energie_moyenne_distribuees_par_jour_sta,
        {% if loop.first %}
        puissance as puissance_moyenne_sta,
        (taux_de_disponibilite / 100)::decimal(6,4) as taux_de_dispo_moyen_sta,
        nbre_de_sessions_par_jour::decimal(5,2) as nombre_de_sessions_sta_par_jour_moyen,
        prix_moyen_de_vente::decimal(6,4) as prix_moyen_sta
        {% else %}
        puissance_moyenne_sta, segment_puissance_sta, nom_region, nom_departement,
        taux_de_dispo_moyen_sta, nombre_de_sessions_sta_par_jour_moyen, prix_moyen_sta,
        nb_de_jours_avec_donnees_valides_sta, parc_bdt as parc_bdt_sta
        {% endif %}
    from ({{ lot_vault(nom) }}) s
    {% if not loop.last %}union all by name{% endif %}
    {% endfor %}
),
descriptif as (
    select * replace (
        {% for col in ['segment_puissance_sta', 'nom_region', 'nom_departement'] %}
        last_value({{ col }} ignore nulls) over historique as {{ col }}{{ ',' if not loop.last }}
        {% endfor %}
    )
    from observations
    window historique as (partition by station_hk order by load_datetime)
)
select *,
    {{ automate_dv.hash('nom_operateur', 'operateur_hk') }},
    {{ automate_dv.hash('nom_plateforme_bdt', 'plateforme_hk') }},
    {{ automate_dv.hash(['id_station', 'nom_operateur'], 'station_operateur_hk') }},
    {{ automate_dv.hash(['nom_operateur', 'nom_plateforme_bdt'], 'operateur_plateforme_hk') }},
    {{ automate_dv.hash(var('satellites_irve')['station_1'], 'statique_hashdiff', true) }},
    {{ automate_dv.hash(var('satellites_irve')['station_2'], 'dynamique_hashdiff', true) }}
from descriptif
