-- Time-to-close by request type (types with >= 1,500 requests in 2023-2025).
WITH by_type AS (
    SELECT
        service_name,
        mode(agency_responsible)                         AS agency,
        count(*)                                         AS requests,
        quantile_disc(dur, 0.5)                          AS median_raw,
        quantile_disc(dur, 0.9)                          AS p90_raw,
        avg(is_open::INTEGER)                            AS pct_open,
        avg((dur <= 7)::INTEGER)                         AS pct_within_7d,
        avg((dur <= 30)::INTEGER)                        AS pct_within_30d,
        avg(bulk_closed::INTEGER)                        AS pct_bulk_closed
    FROM scoped
    GROUP BY service_name
    HAVING count(*) >= 1500
)
SELECT
    service_name,
    agency,
    requests,
    not_reached(median_raw)                              AS median_days,
    not_reached(p90_raw)                                 AS p90_days,
    pct_open,
    pct_within_7d,
    pct_within_30d,
    pct_bulk_closed,
    rank() OVER (ORDER BY median_raw)                    AS speed_rank,
    rank() OVER (ORDER BY requests DESC)                 AS volume_rank
FROM by_type
ORDER BY median_raw
