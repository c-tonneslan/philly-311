-- Median days to close for the 8 highest-volume request types, by district.
WITH top_types AS (
    SELECT service_name FROM scoped
    WHERE district IS NOT NULL
    GROUP BY 1 ORDER BY count(*) DESC LIMIT 8
)
SELECT
    service_name,
    district,
    'District ' || district                              AS district_label,
    count(*)                                             AS requests,
    not_reached(quantile_disc(dur, 0.5))                 AS median_days
FROM scoped
JOIN top_types USING (service_name)
WHERE district IS NOT NULL
GROUP BY ALL
ORDER BY service_name, district
