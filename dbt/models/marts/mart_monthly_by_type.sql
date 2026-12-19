-- Monthly volume and median days to close for the 6 highest-volume request types.
with scoped as (
    select * from {{ ref('int_scoped_cases') }}
),

top_types as (
    select service_name from scoped group by 1 order by count(*) desc limit 6
)

select
    req_month                                            as month,
    service_name,
    count(*)                                             as requests,
    {{ not_reached('quantile_disc(dur, 0.5)') }}         as median_days,
    avg((dur <= 7)::INTEGER)                             as pct_within_7d
from scoped
join top_types using (service_name)
group by all
order by month, service_name
