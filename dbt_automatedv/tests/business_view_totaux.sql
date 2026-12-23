with mesures as (
    select * from {{ ref('srv_irve_pdc_2') }}
    qualify row_number() over (partition by pdc_hk, millesime order by load_datetime desc) = 1
),
source_pdc as (
    select millesime, count(*) as points,
        sum(energie_delivree_totale_pdc) as energie, sum(nb_total_de_sessions_pdc) as sessions
    from mesures
    where exists (select 1 from {{ ref('link_pdc_station') }} l where l.pdc_hk = mesures.pdc_hk)
    group by millesime
),
bilan as (
    select millesime, sum(nb_pdc) as points, sum(energie_kwh) as energie, sum(nb_sessions) as sessions
    from {{ ref('fct_recharge_station_trimestre') }}
    group by millesime
)
select millesime
from source_pdc s full join bilan b using (millesime)
where s.points is distinct from b.points
   or s.energie is distinct from b.energie
   or s.sessions is distinct from b.sessions
