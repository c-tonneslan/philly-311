-- LEGACY reference build. The dashboard now comes from the dbt project in
-- dbt/, which reproduces this file's output exactly (checked by
-- ingest/parity.py in CI). Kept so that check has something to compare to.
-- Run from the repo root:  python ingest/build_db.py   (or the duckdb CLI)

INSTALL spatial;
LOAD spatial;
SET TimeZone = 'America/New_York';

-- Reference layers --------------------------------------------------------
CREATE OR REPLACE TABLE council_districts AS
SELECT district::INTEGER AS district, geom
FROM ST_Read('data/raw/council_districts_2024.geojson');

CREATE OR REPLACE TABLE tracts AS
SELECT GEOID AS geoid, geom
FROM ST_Read('data/raw/census_tracts_2020.geojson');

-- ACS 5-year median household income. Census uses negative sentinels
-- (e.g. -666666666) for suppressed estimates, so null those out.
CREATE OR REPLACE TABLE tract_income AS
SELECT
    lpad(geoid::VARCHAR, 11, '0')                                  AS geoid,
    CASE WHEN median_hh_income > 0 THEN median_hh_income END        AS median_hh_income,
    CASE WHEN median_hh_income > 0 THEN median_hh_income_moe END    AS median_hh_income_moe,
    population,
    acs_release
FROM read_csv('data/raw/tract_income.csv', types = {'geoid': 'VARCHAR'});

-- Raw cases, typed ---------------------------------------------------------
-- CARTO serves timestamps as UTC; we keep TIMESTAMPTZ and let the session
-- time zone (America/New_York) drive month/day-of-week bucketing.
CREATE OR REPLACE TABLE cases_raw AS
SELECT
    service_request_id,
    status,
    status_notes,
    trim(service_name)                      AS service_name,
    service_code,
    agency_responsible,
    requested_datetime::TIMESTAMPTZ         AS requested_at,
    closed_datetime::TIMESTAMPTZ            AS closed_at,
    zipcode,
    CASE WHEN lat BETWEEN 39.8 AND 40.2 AND lon BETWEEN -75.4 AND -74.9 THEN lat END AS lat,
    CASE WHEN lat BETWEEN 39.8 AND 40.2 AND lon BETWEEN -75.4 AND -74.9 THEN lon END AS lon
FROM read_parquet('data/raw/cases/*.parquet');

-- Point-in-polygon lookups, done once per distinct location.
CREATE OR REPLACE TEMP TABLE points AS
SELECT DISTINCT lat, lon, ST_Point(lon, lat) AS pt
FROM cases_raw WHERE lat IS NOT NULL;

CREATE OR REPLACE TEMP TABLE point_district AS
SELECT p.lat, p.lon, d.district
FROM points p JOIN council_districts d ON ST_Within(p.pt, d.geom);

CREATE OR REPLACE TEMP TABLE point_tract AS
SELECT p.lat, p.lon, t.geoid
FROM points p JOIN tracts t ON ST_Within(p.pt, t.geom);

-- Analysis table ----------------------------------------------------------
CREATE OR REPLACE TABLE cases AS
WITH base AS (
    SELECT
        c.*,
        year(c.requested_at)                                         AS req_year,
        date_trunc('month', c.requested_at)::DATE                    AS req_month,
        date_diff('second', c.requested_at, c.closed_at) / 86400.0   AS days_to_close,
        c.closed_at IS NULL                                          AS is_open,
        c.service_name = 'Information Request'                       AS is_info_request,
        pd.district,
        pt.geoid
    FROM cases_raw c
    LEFT JOIN point_district pd USING (lat, lon)
    LEFT JOIN point_tract   pt USING (lat, lon)
),
flagged AS (
    SELECT
        *,
        -- Closed within one minute of being opened (includes 0-second closes).
        coalesce(days_to_close * 86400 <= 60, FALSE)                 AS closed_instantly,
        coalesce(status_notes = 'Duplicate Request', FALSE)          AS noted_duplicate,
        -- "Apparent duplicate": same request type at the same spot
        -- (coordinates rounded to ~10 m) within 7 days of an earlier request.
        -- service_request_id breaks ties between same-second requests so the
        -- flag lands on the same row every run.
        lat IS NOT NULL AND requested_at - lag(requested_at) OVER (
            PARTITION BY service_name, round(lat, 4), round(lon, 4)
            ORDER BY requested_at, service_request_id
        ) <= INTERVAL 7 DAY                                          AS apparent_duplicate
    FROM base
),
close_days AS (
    -- Per request type and close date: how many cases closed, and how old
    -- they were. Used to spot administrative backlog purges.
    SELECT
        *,
        count(*) OVER w                                              AS same_day_type_closes,
        median(days_to_close) OVER w                                 AS same_day_type_median_age
    FROM flagged
    WINDOW w AS (PARTITION BY service_name, closed_at::DATE)
)
SELECT
    * EXCLUDE (same_day_type_closes, same_day_type_median_age),
    -- "Bulk closure": closed on a day when 500+ cases of the same type were
    -- closed and the typical case closed that day was over 30 days old.
    coalesce(NOT is_info_request AND closed_at IS NOT NULL
             AND same_day_type_closes >= 500
             AND same_day_type_median_age > 30, FALSE)               AS bulk_closed,
    -- The population used for every time-to-close statistic.
    NOT is_info_request AND NOT closed_instantly                     AS in_scope
FROM close_days;

-- Snapshot metadata: the most recent close date tells us when the pull
-- happened, and therefore how long the newest open cases have been open.
CREATE OR REPLACE TABLE snapshot AS
SELECT
    max(closed_at)::DATE                                   AS snapshot_date,
    max(requested_at)::DATE                                AS last_request_date,
    date_diff('day', max(requested_at), max(closed_at))    AS min_followup_days
FROM cases;

DROP TABLE cases_raw;

-- Shared helpers for the marts -----------------------------------------------
-- Open cases are treated as "not closed yet": we give them an infinite
-- duration so they sort last. Every case has at least `min_followup_days`
-- (350) days of follow-up, so any percentile below that is exact. Percentiles
-- above it could shift as old open cases close, so they are reported as NULL
-- and shown as "> 350 days".
CREATE OR REPLACE MACRO dur_or_inf(d) AS coalesce(d, 'infinity'::DOUBLE);
CREATE OR REPLACE MACRO not_reached(x) AS
    CASE WHEN x > (SELECT min_followup_days FROM snapshot) THEN NULL ELSE x END;

CREATE OR REPLACE VIEW scoped AS
SELECT *, dur_or_inf(days_to_close) AS dur
FROM cases
WHERE in_scope;

-- Citywide median time-to-close for each request type and year: the yardstick
-- for the type-adjusted comparisons across districts and income groups.
CREATE OR REPLACE TABLE type_year_median AS
SELECT service_name, req_year, quantile_disc(dur, 0.5) AS city_median_days, count(*) AS n
FROM scoped
GROUP BY ALL;

CREATE OR REPLACE VIEW scoped_adj AS
SELECT
    s.*,
    t.city_median_days,
    -- 1 if this case closed faster than the citywide median for its type+year.
    (s.dur < t.city_median_days)::INTEGER AS beat_city_median
FROM scoped s
JOIN type_year_median t USING (service_name, req_year);
