-- One row per 2020 census tract, with its boundary polygon.
select
    GEOID as geoid,
    geom
from {{ source('raw', 'census_tracts') }}
