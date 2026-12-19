-- One row per census tract. Census uses negative sentinels (e.g. -666666666)
-- for suppressed estimates, so those become NULL.
select
    lpad(geoid::VARCHAR, 11, '0')                                           as geoid,
    case when median_hh_income > 0 then median_hh_income::DOUBLE end       as median_hh_income,
    case when median_hh_income > 0 then median_hh_income_moe::DOUBLE end   as median_hh_income_moe,
    population::DOUBLE                                                      as population,
    acs_release
from {{ source('raw', 'tract_income') }}
