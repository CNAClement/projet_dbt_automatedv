{{ config(materialized='table') }}

with mesures_pdc as (
    select * from {{ ref('srv_irve_pdc_2') }}
    qualify row_number() over (partition by pdc_hk, millesime order by load_datetime desc) = 1
),
descriptif_pdc as (
    select * from {{ ref('srv_irve_pdc_1') }}
    qualify row_number() over (partition by pdc_hk order by load_datetime desc) = 1
),
activite as (
    select l.station_hk, m.millesime,
        make_date(left(m.millesime, 4)::integer, right(m.millesime, 1)::integer * 3 - 2, 1) as debut_trimestre,
        count(*) as nb_pdc,
        count(m.energie_delivree_totale_pdc) as nb_pdc_avec_energie,
        sum(m.energie_delivree_totale_pdc) as energie_kwh,
        sum(m.nb_total_de_sessions_pdc)::bigint as nb_sessions,
        sum(m.energie_delivree_totale_pdc * m.prix_moyen_pdc) as recettes_estimees_eur,
        sum(d.puissance_max_pdc) as puissance_installee_kw,
        avg(m.taux_de_dispo_moyen_pdc) as disponibilite_moyenne_pdc,
        string_agg(distinct d.nom_operateur, ', ' order by d.nom_operateur) as operateurs_pdc
    from mesures_pdc m
    join {{ ref('hrv_irve_pdc') }} p using (pdc_hk)
    join {{ ref('link_pdc_station') }} l using (pdc_hk)
    left join descriptif_pdc d using (pdc_hk)
    group by l.station_hk, m.millesime
),
mesures_station as (
    select * from {{ ref('srv_irve_station_2') }}
    qualify row_number() over (partition by station_hk, millesime order by load_datetime desc) = 1
),
descriptif_station as (
    select * from {{ ref('srv_irve_station_1') }}
    qualify row_number() over (partition by station_hk order by load_datetime desc) = 1
),
parc as (
    select * from {{ ref('srv_irve_station_3') }}
    qualify row_number() over (partition by station_hk order by load_datetime desc) = 1
),
operateurs as (
    select * from {{ ref('srv_irve_operateur') }}
    qualify row_number() over (partition by operateur_hk order by load_datetime desc) = 1
),
plateformes as (
    select * from {{ ref('srv_irve_plateforme') }}
    qualify row_number() over (partition by plateforme_hk order by load_datetime desc) = 1
),
reseau as (
    select l.station_hk,
        string_agg(distinct o.nom_operateur, ', ' order by o.nom_operateur) as operateurs_station,
        string_agg(distinct p.nom_plateforme_bdt, ', ' order by p.nom_plateforme_bdt) as plateformes
    from {{ ref('link_station_operateur') }} l
    join {{ ref('hrv_irve_operateur') }} using (operateur_hk)
    join operateurs o using (operateur_hk)
    left join {{ ref('link_operateur_plateforme') }} using (operateur_hk)
    left join {{ ref('hrv_irve_plateforme') }} using (plateforme_hk)
    left join plateformes p using (plateforme_hk)
    group by l.station_hk
),
part_ve as (
    select * from {{ ref('srv_commune_irve') }}
    qualify row_number() over (partition by commune_hk, millesime order by load_datetime desc) = 1
),
{% for niveau, banatic, insee in [
    ('commune', 'mrv_commune_banatic_tb_banatic_commune', 'mrv_commune_insee_metadonnees_commune'),
    ('departement', 'srv_departement_banatic_tb_banatic_departement', 'srv_departement_insee_metadonnees_departement'),
    ('region', 'mrv_region_banatic_tb_banatic_region', 'srv_region_insee_metadonnes_region'),
    ('intercommunalite', 'mrv_intercommunalite_banatic_intercommunalites', 'srv_intercommunalites_insee_metadonnes_intercommunalite')
] %}
{{ niveau }} as (
    select h.*, b.* exclude ({{ niveau }}_hk, load_datetime, record_source), i.intitule
    from {{ ref('hrv_' ~ niveau) }} h
    left join (
        select * from {{ ref(banatic) }}
        qualify row_number() over (partition by {{ niveau }}_hk order by millesime desc, load_datetime desc) = 1
    ) b using ({{ niveau }}_hk)
    left join (
        select * from {{ ref(insee) }}
        qualify row_number() over (partition by {{ niveau }}_hk order by load_datetime desc) = 1
    ) i using ({{ niveau }}_hk)
),
{% endfor %}
groupements as (
    select siren_membre,
        string_agg(distinct coalesce(intitule, nom_du_groupement), ', ' order by coalesce(intitule, nom_du_groupement)) as intercommunalites
    from intercommunalite
    group by siren_membre
)
select
    s.id_station || ':' || a.millesime as id_station_trimestre,
    s.id_station, a.millesime, a.debut_trimestre,
    c.code_insee_de_la_commune, coalesce(c.intitule, c.nom_de_la_commune) as nom_commune,
    g.intercommunalites, coalesce(dep.intitule, dep.nom_du_departement) as departement,
    coalesce(reg.intitule, reg.nom_de_la_region) as region, v.part_ve,
    d.segment_puissance_sta, d.puissance_moyenne_sta, p.parc_bdt_sta,
    r.operateurs_station, r.plateformes, a.operateurs_pdc,
    m.taux_de_dispo_moyen_sta, m.prix_moyen_sta,
    a.nb_pdc, a.nb_pdc_avec_energie, a.puissance_installee_kw, a.disponibilite_moyenne_pdc,
    a.energie_kwh, a.nb_sessions, a.recettes_estimees_eur,
    a.energie_kwh / nullif(a.nb_sessions, 0) as kwh_par_session,
    a.recettes_estimees_eur / nullif(a.energie_kwh, 0) as prix_pondere_eur_kwh
from activite a
join {{ ref('hrv_irve_station') }} s using (station_hk)
left join mesures_station m using (station_hk, millesime)
left join descriptif_station d using (station_hk)
left join parc p using (station_hk)
left join reseau r using (station_hk)
left join {{ ref('link_station_commune') }} l using (station_hk)
left join commune c using (commune_hk)
left join part_ve v on v.commune_hk = c.commune_hk and v.millesime = a.millesime
left join departement dep on dep.code_du_departement = c.n__du_departement
left join region reg on reg.code_region = dep.code_de_la_region
left join groupements g on g.siren_membre = c.siren
