-- Same type-adjusted measure, split by request type, to check whether the
-- income pattern holds within individual services or is driven by one or two.
WITH tq AS (
    SELECT geoid, ntile(5) OVER (ORDER BY median_hh_income) AS income_quintile
    FROM tract_income WHERE median_hh_income IS NOT NULL
),
top_types AS (
    SELECT service_name FROM scoped WHERE geoid IS NOT NULL
    GROUP BY 1 ORDER BY count(*) DESC LIMIT 8
)
SELECT
    s.service_name,
    tq.income_quintile,
    CASE tq.income_quintile WHEN 1 THEN 'Q1 (lowest)' WHEN 5 THEN 'Q5 (highest)'
         ELSE 'Q' || tq.income_quintile END              AS quintile_label,
    count(*)                                             AS requests,
    avg(s.beat_city_median)                              AS pct_beat_city_median,
    not_reached(quantile_disc(s.dur, 0.5))               AS median_days
FROM scoped_adj s
JOIN tq USING (geoid)
JOIN top_types USING (service_name)
GROUP BY ALL
ORDER BY s.service_name, tq.income_quintile
