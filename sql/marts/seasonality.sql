-- Seasonality index for the 12 highest-volume request types:
-- average requests in a calendar month / average requests per month (x100).
WITH top_types AS (
    SELECT service_name FROM scoped GROUP BY 1 ORDER BY count(*) DESC LIMIT 12
),
monthly AS (
    SELECT service_name, req_month, count(*) AS n
    FROM scoped JOIN top_types USING (service_name)
    GROUP BY ALL
),
by_moy AS (
    SELECT service_name, month(req_month) AS month_num, avg(n) AS avg_requests
    FROM monthly GROUP BY ALL
)
SELECT
    service_name,
    month_num,
    strftime(make_date(2000, month_num, 1), '%b')        AS month_name,
    avg_requests,
    round(100 * avg_requests / avg(avg_requests) OVER (PARTITION BY service_name)) AS seasonal_index
FROM by_moy
ORDER BY service_name, month_num
