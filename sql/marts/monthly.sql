-- Monthly volume and time-to-close for service requests (cohort = month opened).
SELECT
    req_month                                            AS month,
    count(*)                                             AS requests,
    not_reached(quantile_disc(dur, 0.5))                 AS median_days,
    avg((dur <= 7)::INTEGER)                             AS pct_within_7d,
    count(*) FILTER (WHERE service_name = 'Rubbish/Recyclable Material Collection') AS rubbish_requests
FROM scoped
GROUP BY ALL
ORDER BY month
