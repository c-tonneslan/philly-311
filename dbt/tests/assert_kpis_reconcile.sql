-- Every record is exactly one of: information request, instant close, or
-- in-scope service request; and the headline count matches fct_cases.
with k as (select * from {{ ref('mart_kpis') }}),
f as (select count(*) filter (where in_scope) as in_scope from {{ ref('fct_cases') }})
select k.*, f.in_scope
from k cross join f
where k.total_requests <> k.info_requests + k.instant_closes + k.service_requests
   or k.service_requests <> f.in_scope
   or k.open_service_requests > k.service_requests
