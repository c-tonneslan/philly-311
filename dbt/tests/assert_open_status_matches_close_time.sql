{{ config(severity='warn') }}
-- The source `status` should agree with whether there is a close time. This
-- holds for the 2023-2025 pull, but it's the City's data, not ours, so a
-- mismatch is a warning to look at rather than a failed build.
select service_request_id, status, closed_at
from {{ ref('fct_cases') }}
where is_open <> (status = 'Open')
