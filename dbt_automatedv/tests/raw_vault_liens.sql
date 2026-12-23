{% for lien, gauche, droite in [
    ('pdc_station', 'pdc', 'station'),
    ('station_operateur', 'station', 'operateur'),
    ('operateur_plateforme', 'operateur', 'plateforme'),
    ('station_commune', 'station', 'commune')
] %}
select '{{ lien }}' as lien, l.{{ lien }}_hk as cle
from {{ ref('link_' ~ lien) }} l
left join {{ ref('hrv_irve_' ~ gauche) }} g using ({{ gauche }}_hk)
left join {{ ref('hrv_commune' if droite == 'commune' else 'hrv_irve_' ~ droite) }} d using ({{ droite }}_hk)
where g.{{ gauche }}_hk is null or d.{{ droite }}_hk is null
union all
{% endfor %}
select 'pdc_non_rattache', e.pdc_hk
from ({{ lot_vault('hstg_retour_ecube_enrichi') }}) e
left join {{ ref('ref_simule_factice_stations') }} r on e.id_station = r.id_station_public
left join {{ ref('link_pdc_station') }} l on l.pdc_hk = e.pdc_hk and l.station_hk = r.station_hk
where l.pdc_hk is null
