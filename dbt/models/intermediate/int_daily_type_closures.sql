-- Per request type and local close date: how many cases closed that day and
-- how old the typical one was. A day with 500+ same-type closes whose median
-- age is over 30 days is an administrative backlog purge, not normal work.
-- Grain: one row per (service_name, close_date); open cases are excluded.
select
    service_name,
    closed_at_local::DATE                                        as close_date,
    count(*)                                                     as closes,
    median(days_to_close)                                        as median_age_days,
    count(*) >= 500 and median(days_to_close) > 30               as is_bulk_close_day
from {{ ref('int_cases_geocoded') }}
where closed_at is not null
group by all
