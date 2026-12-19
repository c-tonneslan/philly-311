{{ config(materialized='table') }}
-- Data-quality flags. Nothing is removed; later models filter on `in_scope`.
-- Grain: one row per case.
with flagged as (
    select
        c.*,
        -- Instant close: closed within one minute of opening (includes 0 s).
        coalesce(c.days_to_close * 86400 <= 60, false)            as closed_instantly,
        -- The City's own label, rarely used.
        coalesce(c.status_notes = 'Duplicate Request', false)     as noted_duplicate,
        -- Apparent duplicate: same request type at the same spot (coordinates
        -- rounded to ~10 m) within 7 days of the previous such request. NULL
        -- for the first request at a spot (no predecessor).
        -- "7 days" is measured on the local wall clock, so a gap that spans a
        -- DST change still counts as 7 calendar days. (The legacy SQL got this
        -- implicitly from its America/New_York session; the parity check
        -- caught it when this model first ran under UTC.)
        c.lat is not null and c.requested_at_local - lag(c.requested_at_local) over (
            partition by c.service_name, round(c.lat, 4), round(c.lon, 4)
            -- service_request_id breaks ties between same-second requests so
            -- the flag lands on the same row every run.
            order by c.requested_at, c.service_request_id
        ) <= interval 7 day                                       as apparent_duplicate
    from {{ ref('int_cases_geocoded') }} c
)

select
    f.*,
    -- Bulk close: closed on a backlog-purge day for its type.
    coalesce(not f.is_info_request and f.closed_at is not null
             and d.is_bulk_close_day, false)                      as bulk_closed,
    -- The population behind every time-to-close statistic.
    not f.is_info_request and not f.closed_instantly             as in_scope
from flagged f
left join {{ ref('int_daily_type_closures') }} d
    on f.service_name = d.service_name
   and f.closed_at_local::DATE = d.close_date
