-- In-scope cases with the citywide median for their type and year attached.
-- beat_city_median = 1 if the case closed faster than that median, so the
-- average over any group is the type-adjusted score (50% = typical).
select
    s.*,
    t.city_median_days,
    (s.dur < t.city_median_days)::INTEGER as beat_city_median
from {{ ref('int_scoped_cases') }} s
join {{ ref('int_type_year_medians') }} t using (service_name, req_year)
