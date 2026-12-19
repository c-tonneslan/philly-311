-- Council district comparison: raw time-to-close, and a type-adjusted measure
-- (share of requests closed faster than the citywide median for the same
-- request type and year; 50% = typical).
WITH d AS (
    SELECT
        district,
        count(*)                                         AS requests,
        quantile_disc(dur, 0.5)                          AS median_raw,
        quantile_disc(dur, 0.9)                          AS p90_raw,
        avg(is_open::INTEGER)                            AS pct_open,
        avg(beat_city_median)                            AS pct_beat_city_median
    FROM scoped_adj
    WHERE district IS NOT NULL
    GROUP BY district
)
SELECT
    district,
    'District ' || district                              AS district_label,
    requests,
    not_reached(median_raw)                              AS median_days,
    not_reached(p90_raw)                                 AS p90_days,
    pct_open,
    pct_beat_city_median,
    -- Normal-approximation 95% CI. Cases are not independent (same blocks,
    -- same crews), so treat this as a lower bound on the real uncertainty.
    1.96 * sqrt(pct_beat_city_median * (1 - pct_beat_city_median) / requests) AS ci95,
    rank() OVER (ORDER BY pct_beat_city_median DESC)     AS adjusted_rank
FROM d
ORDER BY district
