-- Response times by the median household income of the census tract where the
-- request was made. Tracts are split into quintiles (roughly equal numbers of
-- tracts); tracts with suppressed income estimates are excluded.
WITH tq AS (
    SELECT geoid, median_hh_income,
           ntile(5) OVER (ORDER BY median_hh_income) AS income_quintile
    FROM tract_income
    WHERE median_hh_income IS NOT NULL
),
q AS (
    SELECT
        tq.income_quintile,
        count(*)                                         AS requests,
        count(DISTINCT s.geoid)                          AS tracts,
        quantile_disc(s.dur, 0.5)                        AS median_raw,
        avg(s.is_open::INTEGER)                          AS pct_open,
        avg(s.beat_city_median)                          AS pct_beat_city_median
    FROM scoped_adj s JOIN tq USING (geoid)
    GROUP BY ALL
)
SELECT
    q.income_quintile,
    CASE q.income_quintile WHEN 1 THEN 'Lowest income' WHEN 5 THEN 'Highest income'
         ELSE 'Quintile ' || q.income_quintile END       AS quintile_label,
    (SELECT min(median_hh_income) FROM tq WHERE tq.income_quintile = q.income_quintile) AS income_min,
    (SELECT max(median_hh_income) FROM tq WHERE tq.income_quintile = q.income_quintile) AS income_max,
    q.tracts,
    q.requests,
    not_reached(q.median_raw)                            AS median_days,
    q.pct_open,
    q.pct_beat_city_median,
    1.96 * sqrt(q.pct_beat_city_median * (1 - q.pct_beat_city_median) / q.requests) AS ci95
FROM q
ORDER BY q.income_quintile
