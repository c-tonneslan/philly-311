-- Median days to close for the 8 highest-volume request types, by district.
with scoped as (
    select * from {{ ref('int_scoped_cases') }}
),

top_types as (
    select service_name from scoped
    where district is not null
    group by 1 order by count(*) desc limit 8
)

select
    service_name,
    district,
    'District ' || district                              as district_label,
    count(*)                                             as requests,
    {{ not_reached('quantile_disc(dur, 0.5)') }}         as median_days
from scoped
join top_types using (service_name)
where district is not null
group by all
order by service_name, district
