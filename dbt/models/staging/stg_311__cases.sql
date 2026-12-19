-- One row per 311 record, typed and cleaned. No rows are dropped here.
--   * timestamps: UTC strings -> TIMESTAMPTZ instants, plus Philadelphia
--     wall-clock copies for calendar bucketing
--   * coordinates outside a box around the city (including 0,0) -> NULL
with source as (
    select * from {{ source('raw', 'cases') }}
),

typed as (
    select
        service_request_id,
        status,
        status_notes,
        trim(service_name)                      as service_name,
        service_code,
        agency_responsible,
        requested_datetime::TIMESTAMPTZ         as requested_at,
        closed_datetime::TIMESTAMPTZ            as closed_at,
        zipcode,
        lat between 39.8 and 40.2 and lon between -75.4 and -74.9 as has_valid_location,
        lat,
        lon
    from source
)

select
    service_request_id,
    status,
    status_notes,
    service_name,
    service_code,
    agency_responsible,
    requested_at,
    closed_at,
    {{ to_local('requested_at') }}          as requested_at_local,
    {{ to_local('closed_at') }}             as closed_at_local,
    zipcode,
    case when has_valid_location then lat end as lat,
    case when has_valid_location then lon end as lon
from typed
