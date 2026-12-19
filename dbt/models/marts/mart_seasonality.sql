-- Seasonality index for the 12 highest-volume request types:
-- average requests in a calendar month / average requests per month (x100).
with scoped as (
    select * from {{ ref('int_scoped_cases') }}
),

top_types as (
    select service_name from scoped group by 1 order by count(*) desc limit 12
),

monthly as (
    select service_name, req_month, count(*) as n
    from scoped
    join top_types using (service_name)
    group by all
),

by_moy as (
    select service_name, month(req_month) as month_num, avg(n) as avg_requests
    from monthly
    group by all
)

select
    service_name,
    month_num,
    strftime(make_date(2000, month_num, 1), '%b')        as month_name,
    avg_requests,
    round(100 * avg_requests / avg(avg_requests) over (partition by service_name)) as seasonal_index
from by_moy
order by service_name, month_num
