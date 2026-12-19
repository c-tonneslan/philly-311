-- Snapshot metadata (one row). The most recent close tells us when the data
-- was pulled, and so how long the newest open cases have been open.
select
    ({{ to_local('max(closed_at)') }})::DATE                     as snapshot_date,
    ({{ to_local('max(requested_at)') }})::DATE                  as last_request_date,
    date_diff('day', {{ to_local('max(requested_at)') }},
                     {{ to_local('max(closed_at)') }})            as min_followup_days
from {{ ref('int_cases_geocoded') }}
