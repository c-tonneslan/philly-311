-- Service requests in scope for time-to-close statistics (no information
-- requests, no instant closes), with `dur` = days to close, or +infinity if
-- still open.
select
    *,
    {{ dur_or_inf('days_to_close') }} as dur
from {{ ref('int_cases_flagged') }}
where in_scope
