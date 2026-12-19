{{ config(materialized='table') }}
-- Citywide median time to close for each request type and year: the yardstick
-- for the type-adjusted comparisons across districts and income groups.
select
    service_name,
    req_year,
    quantile_disc(dur, 0.5) as city_median_days,
    count(*)                as n
from {{ ref('int_scoped_cases') }}
group by all
