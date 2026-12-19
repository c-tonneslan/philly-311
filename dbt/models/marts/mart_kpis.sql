-- Headline numbers for the dashboard's front page (one row).
with cases as (
    select *, {{ dur_or_inf('days_to_close') }} as dur
    from {{ ref('fct_cases') }}
),

agg as (
    select
        count(*)                                                    as total_requests,
        count(*) filter (where is_info_request)                     as info_requests,
        count(*) filter (where not is_info_request and closed_instantly) as instant_closes,
        count(*) filter (where in_scope)                            as service_requests,
        count(*) filter (where in_scope and is_open)                as open_service_requests,
        avg(is_open::INTEGER) filter (where in_scope)               as pct_open,
        quantile_disc(dur, 0.5) filter (where in_scope)             as median_raw,
        quantile_disc(dur, 0.9) filter (where in_scope)             as p90_raw,
        count(distinct service_name) filter (where in_scope)        as request_types,
        avg((district is not null)::INTEGER) filter (where in_scope) as pct_geocoded,
        ({{ to_local('min(requested_at)') }})::DATE                 as first_request_date,
        ({{ to_local('max(requested_at)') }})::DATE                 as last_request_date
    from cases
)

select
    agg.total_requests,
    agg.info_requests,
    agg.instant_closes,
    agg.service_requests,
    agg.open_service_requests,
    agg.pct_open,
    {{ not_reached('agg.median_raw') }}                            as median_days,
    {{ not_reached('agg.p90_raw') }}                               as p90_days,
    agg.request_types,
    agg.pct_geocoded,
    snap.snapshot_date,
    snap.min_followup_days,
    agg.first_request_date,
    agg.last_request_date
from agg
cross join {{ ref('int_snapshot_meta') }} snap
