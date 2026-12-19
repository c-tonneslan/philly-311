-- Council district comparison: raw time to close, and a type-adjusted measure
-- (share of requests closed faster than the citywide median for the same
-- request type and year; 50% = typical).
with d as (
    select
        district,
        count(*)                                         as requests,
        quantile_disc(dur, 0.5)                          as median_raw,
        quantile_disc(dur, 0.9)                          as p90_raw,
        avg(is_open::INTEGER)                            as pct_open,
        avg(beat_city_median)                            as pct_beat_city_median
    from {{ ref('int_scoped_cases_adj') }}
    where district is not null
    group by district
)

select
    district,
    'District ' || district                              as district_label,
    requests,
    {{ not_reached('median_raw') }}                      as median_days,
    {{ not_reached('p90_raw') }}                         as p90_days,
    pct_open,
    pct_beat_city_median,
    -- Normal-approximation 95% CI. Cases are not independent (same blocks,
    -- same crews), so treat this as a lower bound on the real uncertainty.
    1.96 * sqrt(pct_beat_city_median * (1 - pct_beat_city_median) / requests) as ci95,
    rank() over (order by pct_beat_city_median desc)     as adjusted_rank
from d
order by district
