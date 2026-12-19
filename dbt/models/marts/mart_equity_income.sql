-- Response times by the median household income of the census tract where the
-- request was made. Tracts are split into quintiles (roughly equal numbers of
-- tracts); tracts with suppressed income estimates are excluded.
with tq as (
    select geoid, median_hh_income,
           ntile(5) over (order by median_hh_income) as income_quintile
    from {{ ref('stg_acs__tract_income') }}
    where median_hh_income is not null
),

q as (
    select
        tq.income_quintile,
        count(*)                                         as requests,
        count(distinct s.geoid)                          as tracts,
        quantile_disc(s.dur, 0.5)                        as median_raw,
        avg(s.is_open::INTEGER)                          as pct_open,
        avg(s.beat_city_median)                          as pct_beat_city_median
    from {{ ref('int_scoped_cases_adj') }} s
    join tq using (geoid)
    group by all
)

select
    q.income_quintile,
    case q.income_quintile when 1 then 'Lowest income' when 5 then 'Highest income'
         else 'Quintile ' || q.income_quintile end       as quintile_label,
    (select min(median_hh_income) from tq where tq.income_quintile = q.income_quintile) as income_min,
    (select max(median_hh_income) from tq where tq.income_quintile = q.income_quintile) as income_max,
    q.tracts,
    q.requests,
    {{ not_reached('q.median_raw') }}                    as median_days,
    q.pct_open,
    q.pct_beat_city_median,
    1.96 * sqrt(q.pct_beat_city_median * (1 - q.pct_beat_city_median) / q.requests) as ci95
from q
order by q.income_quintile
