-- Same type-adjusted measure, split by request type, to check whether the
-- income pattern holds within individual services or is driven by one or two.
with tq as (
    select geoid, ntile(5) over (order by median_hh_income) as income_quintile
    from {{ ref('stg_acs__tract_income') }}
    where median_hh_income is not null
),

top_types as (
    select service_name from {{ ref('int_scoped_cases') }}
    where geoid is not null
    group by 1 order by count(*) desc limit 8
)

select
    s.service_name,
    tq.income_quintile,
    case tq.income_quintile when 1 then 'Q1 (lowest)' when 5 then 'Q5 (highest)'
         else 'Q' || tq.income_quintile end              as quintile_label,
    count(*)                                             as requests,
    avg(s.beat_city_median)                              as pct_beat_city_median,
    {{ not_reached('quantile_disc(s.dur, 0.5)') }}       as median_days
from {{ ref('int_scoped_cases_adj') }} s
join tq using (geoid)
join top_types using (service_name)
group by all
order by s.service_name, tq.income_quintile
