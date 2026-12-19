-- Monthly volume and time to close for service requests (cohort = month opened).
select
    req_month                                            as month,
    count(*)                                             as requests,
    {{ not_reached('quantile_disc(dur, 0.5)') }}         as median_days,
    avg((dur <= 7)::INTEGER)                             as pct_within_7d,
    count(*) filter (where service_name = 'Rubbish/Recyclable Material Collection') as rubbish_requests
from {{ ref('int_scoped_cases') }}
group by all
order by month
