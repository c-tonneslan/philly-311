-- The analysis table: one row per 311 record (2023-2025) with geography,
-- durations and every data-quality flag. Same columns, in the same order, as
-- the legacy `cases` table built by sql/build_db.sql, plus local-time copies
-- of the two timestamps.
select
    service_request_id,
    status,
    status_notes,
    service_name,
    service_code,
    agency_responsible,
    requested_at,
    closed_at,
    zipcode,
    lat,
    lon,
    req_year,
    req_month,
    days_to_close,
    is_open,
    is_info_request,
    district,
    geoid,
    closed_instantly,
    noted_duplicate,
    apparent_duplicate,
    bulk_closed,
    in_scope,
    requested_at_local,
    closed_at_local
from {{ ref('int_cases_flagged') }}
