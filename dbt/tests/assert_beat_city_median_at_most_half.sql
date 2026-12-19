-- By construction, fewer than half of a type's cases can close strictly
-- faster than that type's own (discrete) median. If any type-year shows more,
-- the median join or the beat_city_median flag is wrong.
select service_name, req_year, avg(beat_city_median) as share
from {{ ref('int_scoped_cases_adj') }}
group by all
having avg(beat_city_median) > 0.5
