select debut_trimestre, count(*) as stations, sum(nb_pdc) as points_de_charge,
    sum(energie_kwh) as energie_kwh, sum(nb_sessions) as sessions,
    round(sum(energie_kwh) / nullif(sum(nb_sessions), 0), 2) as kwh_par_session
from {{ ref('fct_recharge_station_trimestre') }}
group by debut_trimestre
order by debut_trimestre
