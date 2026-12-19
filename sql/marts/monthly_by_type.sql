-- Monthly volume and median days to close for the 6 highest-volume request types.
WITH top_types AS (
    SELECT service_name FROM scoped GROUP BY 1 ORDER BY count(*) DESC LIMIT 6
)
SELECT
    req_month                                            AS month,
    service_name,
    count(*)                                             AS requests,
    not_reached(quantile_disc(dur, 0.5))                 AS median_days,
    avg((dur <= 7)::INTEGER)                             AS pct_within_7d
FROM scoped JOIN top_types USING (service_name)
GROUP BY ALL
ORDER BY month, service_name
