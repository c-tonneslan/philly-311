-- A case cannot close before it was opened.
select service_request_id, requested_at, closed_at, days_to_close
from {{ ref('fct_cases') }}
where days_to_close < 0
