-- Cases with their council district and census tract attached, plus the
-- derived fields every later model needs. Grain: one row per case.
select
    c.service_request_id,
    c.status,
    c.status_notes,
    c.service_name,
    c.service_code,
    c.agency_responsible,
    c.requested_at,
    c.closed_at,
    c.zipcode,
    c.lat,
    c.lon,
    -- Calendar buckets use Philadelphia local time.
    year(c.requested_at_local)                                   as req_year,
    date_trunc('month', c.requested_at_local)::DATE              as req_month,
    -- Durations use the UTC instants (DST-safe).
    date_diff('second', c.requested_at, c.closed_at) / 86400.0   as days_to_close,
    c.closed_at is null                                          as is_open,
    c.service_name = 'Information Request'                       as is_info_request,
    g.district,
    g.geoid,
    c.requested_at_local,
    c.closed_at_local
from {{ ref('stg_311__cases') }} c
left join {{ ref('int_point_geography') }} g
    on c.lat = g.lat and c.lon = g.lon
