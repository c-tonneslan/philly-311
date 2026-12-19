{{ config(materialized='table') }}
-- Point-in-polygon lookups, done once per distinct location rather than once
-- per case (about 360k distinct points vs 1.6M cases). Grain: one row per
-- (lat, lon); a point outside every polygon keeps NULL district / geoid.
with points as (
    select distinct lat, lon, ST_Point(lon, lat) as pt
    from {{ ref('stg_311__cases') }}
    where lat is not null
),

point_district as (
    select p.lat, p.lon, d.district
    from points p
    join {{ ref('stg_gis__council_districts') }} d on ST_Within(p.pt, d.geom)
),

point_tract as (
    select p.lat, p.lon, t.geoid
    from points p
    join {{ ref('stg_gis__census_tracts') }} t on ST_Within(p.pt, t.geom)
)

select
    p.lat,
    p.lon,
    pd.district,
    pt.geoid
from points p
left join point_district pd on p.lat = pd.lat and p.lon = pd.lon
left join point_tract   pt on p.lat = pt.lat and p.lon = pt.lon
