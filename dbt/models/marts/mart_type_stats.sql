-- Time to close by request type (types with >= 1,500 requests in 2023-2025).
with by_type as (
    select
        service_name,
        mode(agency_responsible)                         as agency,
        count(*)                                         as requests,
        quantile_disc(dur, 0.5)                          as median_raw,
        quantile_disc(dur, 0.9)                          as p90_raw,
        avg(is_open::INTEGER)                            as pct_open,
        avg((dur <= 7)::INTEGER)                         as pct_within_7d,
        avg((dur <= 30)::INTEGER)                        as pct_within_30d,
        avg(bulk_closed::INTEGER)                        as pct_bulk_closed
    from {{ ref('int_scoped_cases') }}
    group by service_name
    having count(*) >= 1500
)

select
    service_name,
    agency,
    requests,
    {{ not_reached('median_raw') }}                      as median_days,
    {{ not_reached('p90_raw') }}                         as p90_days,
    pct_open,
    pct_within_7d,
    pct_within_30d,
    pct_bulk_closed,
    rank() over (order by median_raw)                    as speed_rank,
    rank() over (order by requests desc)                 as volume_rank
from by_type
order by median_raw
