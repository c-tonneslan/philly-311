-- One row per 2024 council district, with its boundary polygon.
select
    district::INTEGER as district,
    geom
from {{ source('raw', 'council_districts') }}
