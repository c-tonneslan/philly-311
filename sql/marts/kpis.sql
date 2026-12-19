-- Headline numbers for the dashboard's front page.
SELECT
    count(*)                                                    AS total_requests,
    count(*) FILTER (WHERE is_info_request)                     AS info_requests,
    count(*) FILTER (WHERE NOT is_info_request AND closed_instantly) AS instant_closes,
    count(*) FILTER (WHERE in_scope)                            AS service_requests,
    count(*) FILTER (WHERE in_scope AND is_open)                AS open_service_requests,
    avg(is_open::INTEGER) FILTER (WHERE in_scope)               AS pct_open,
    not_reached(quantile_disc(dur_or_inf(days_to_close), 0.5) FILTER (WHERE in_scope)) AS median_days,
    not_reached(quantile_disc(dur_or_inf(days_to_close), 0.9) FILTER (WHERE in_scope)) AS p90_days,
    count(DISTINCT service_name) FILTER (WHERE in_scope)        AS request_types,
    avg((district IS NOT NULL)::INTEGER) FILTER (WHERE in_scope) AS pct_geocoded,
    (SELECT snapshot_date FROM snapshot)                        AS snapshot_date,
    (SELECT min_followup_days FROM snapshot)                    AS min_followup_days,
    min(requested_at)::DATE                                     AS first_request_date,
    max(requested_at)::DATE                                     AS last_request_date
FROM cases
