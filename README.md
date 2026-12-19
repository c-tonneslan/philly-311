# philly-311

[![CI](https://github.com/c-tonneslan/philly-311/actions/workflows/ci.yml/badge.svg)](https://github.com/c-tonneslan/philly-311/actions/workflows/ci.yml)

**How fast does Philadelphia close 311 requests, and does it depend on where you live?**

A SQL-first analysis of 1.6 million Philadelphia 311 records (2023–2025), published as a static dashboard.

**Live dashboard: https://c-tonneslan.github.io/philly-311/**

[![Dashboard screenshot](docs/screenshot.png)](https://c-tonneslan.github.io/philly-311/)

## Headline findings

Of 1,603,331 311 records opened in 2023–2025, 908,191 (57%) are *Information Requests*: call-center Q&A that is usually closed within a minute. The analysis covers the other **688,401 service requests**. (A further 6,739 that closed within a minute of opening are excluded.)

| | |
|---|---|
| Median time to close | **17 days** |
| Slowest 10% | **over 350 days, or still open** |
| Still open at snapshot (2026-12-16) | **6.9%** (47,833) |

1. **The kind of request matters far more than anything else.** Median time to close ranges from **0.9 days** for homeless-encampment outreach and **4.8 days** for a missed trash pickup, to **29 days** for street defects (potholes etc.), **76 days** for L&I property-maintenance complaints, and **250 days** for abandoned vehicles.
2. **Abandoned vehicles are the biggest backlog.** It's the #2 request type (92,389 requests), and only **5%** close within a month. **23%** were closed in mass cleanups (about 21,000 on October 29 and 31, 2025) rather than one at a time.
3. **Strong seasonality.** Street-defect reports run **53% above average** in March and April (freeze-thaw potholes). Trash, dumping and property-maintenance complaints peak in July and August. Almost everything falls off in December.
4. **The July 2025 DC 33 strike** shows up as **9,076** missed-trash requests in one month, about **4×** a typical month.
5. **Raw neighborhood comparisons mislead.** Council District 1's raw median is 8.2 days and District 4's is 36 days, but most of that gap is request mix. Holding request type constant, the share of requests closed faster than the citywide median for their type runs from **43.6%** (District 3) to **55.4%** (District 6), where 50% is typical.
6. **Lower-income tracts wait somewhat longer for the same service.** Type-adjusted, requests from the lowest-income fifth of census tracts beat the citywide typical time **47.2%** of the time, against **52.2%** in the highest-income fifth. The overall gap is modest and comes mostly from a few services:
   - Missed trash pickups: **40% vs 63%** (medians 6.6 vs 3.7 days)
   - Illegal dumping: **45% vs 61%**
   - Some services run the other way. Street-light outages close faster in lower-income tracts (**55% vs 44%**).

These are descriptive associations, not causal estimates. See [caveats](#caveats).

## How it works

```
CARTO SQL API ──► ingest/ingest.py ──► data/raw/*.parquet (+ district/tract GeoJSON, ACS income)
                                            │
                         dbt/ (dbt-duckdb) ─┤  sources → staging → intermediate → marts
                                            │  typed timestamps, spatial joins, data-quality
                                            │  flags (window functions), 111 data tests
                    ingest/build_dbt.py ────┘  export mart_* ──► dashboard/src/data/*.csv
                                                                              │
                                             Observable Framework (static) ◄──┘ ──► GitHub Pages
```

- **SQL does the analysis.** The [dbt project](#data-modeling-dbt) uses CTEs, window functions (`lag` for repeat reports at the same location, `rank`, `ntile` for income quintiles, `median` per type and day for spotting bulk closures) and DuckDB spatial point-in-polygon joins. The original plain-SQL version (`sql/build_db.sql`, `sql/marts/`) is kept as a reference, and CI checks that dbt reproduces it exactly.
- **Open cases aren't dropped.** They're treated as "not closed yet" (an infinite duration). Every case has at least 350 days of follow-up, so any percentile under 350 days is exact. Anything higher is reported as "> 350 days".
- **The type-adjusted metric:** the share of an area's requests closed faster than the citywide median for the same request type and year. 50% means the area is treated like the city as a whole. No model is required, and it's easy to explain.
- **The dashboard build never calls the API.** CI builds from the committed mart CSVs (~60 KB).

## Reproduce

```sh
git clone https://github.com/c-tonneslan/philly-311 && cd philly-311
python -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python ingest/ingest.py      # ~2 min; ~60 MB Parquet in data/raw/
.venv/bin/python ingest/build_dbt.py   # dbt build → data/philly311.duckdb, then dashboard/src/data/*.csv
cd dashboard && npm ci && npm run dev  # http://127.0.0.1:3000
```

Explore the database directly with `duckdb data/philly311.duckdb` and query `fct_cases`, `int_scoped_cases`, `int_scoped_cases_adj` and the `mart_*` tables.

## Data modeling (dbt)

The SQL layer is a [dbt](https://docs.getdbt.com/) project in [`dbt/`](dbt/), run on DuckDB with [dbt-duckdb](https://github.com/duckdb/dbt-duckdb). There's no warehouse and no server: dbt reads the raw Parquet/GeoJSON/CSV files in place and builds tables in one DuckDB file.

**The dashboard CSVs are now produced by dbt.** `ingest/build_dbt.py` runs `dbt build` and exports the `mart_*` tables. The switch was made only after the parity check below showed byte-identical output on the full 2023–2025 dataset.

### Lineage

```mermaid
flowchart LR
  subgraph sources["sources (data/raw)"]
    s_cases[(raw.cases<br/>Parquet)]
    s_dist[(raw.council_districts<br/>GeoJSON)]
    s_tract[(raw.census_tracts<br/>GeoJSON)]
    s_inc[(raw.tract_income<br/>CSV)]
  end
  subgraph staging
    stg_cases[stg_311__cases]
    stg_dist[stg_gis__council_districts]
    stg_tract[stg_gis__census_tracts]
    stg_inc[stg_acs__tract_income]
  end
  subgraph intermediate
    geo[int_point_geography]
    coded[int_cases_geocoded]
    daily[int_daily_type_closures]
    flagged[int_cases_flagged]
    snap[int_snapshot_meta]
    scoped[int_scoped_cases]
    tym[int_type_year_medians]
    adj[int_scoped_cases_adj]
  end
  subgraph marts
    fct[fct_cases]
    m_kpis[mart_kpis]
    m_dq[mart_data_quality]
    m_time["mart_monthly<br/>mart_monthly_by_type<br/>mart_seasonality<br/>mart_type_stats<br/>mart_district_type_median"]
    m_adj["mart_district_stats<br/>mart_equity_income<br/>mart_equity_income_by_type"]
  end
  s_cases --> stg_cases
  s_dist --> stg_dist
  s_tract --> stg_tract
  s_inc --> stg_inc
  stg_cases --> geo
  stg_dist --> geo
  stg_tract --> geo
  stg_cases --> coded
  geo --> coded
  coded --> daily --> flagged
  coded --> flagged
  coded --> snap
  flagged --> fct
  flagged --> scoped --> tym --> adj
  scoped --> adj
  fct --> m_kpis
  fct --> m_dq
  scoped --> m_time
  adj --> m_adj
  stg_inc --> m_adj
  snap -.-> m_kpis
  snap -.-> m_time
  snap -.-> m_adj
```

| Layer | Models | Materialized | What happens |
|---|---|---|---|
| sources | `raw.cases`, `raw.council_districts`, `raw.census_tracts`, `raw.tract_income` | files, read in place | `read_parquet` / `ST_Read` / `read_csv` via dbt-duckdb `external_location` |
| staging | `stg_*` (4) | views | one model per source: casting, trimming, UTC → Philadelphia time, nulling out-of-city coordinates and Census suppression sentinels |
| intermediate | `int_*` (8) | views; tables for the heavy ones | spatial joins, the duplicate / instant-close / bulk-close flags, the in-scope population, citywide type-year medians |
| marts | `fct_cases` + one `mart_*` per dashboard CSV (10) | tables, contracts enforced | the analysis table and the exact tables the dashboard reads |

### Running it

```sh
.venv/bin/python ingest/build_dbt.py           # dbt build + export (the normal path)

cd dbt                                         # or drive dbt directly
../.venv/bin/dbt build --profiles-dir .        # models + tests, in DAG order
../.venv/bin/dbt build --profiles-dir . -s +mart_district_stats   # one mart and its upstream
../.venv/bin/dbt docs generate --profiles-dir . && ../.venv/bin/dbt docs serve --profiles-dir .
```

By default dbt reads `../data/raw` and writes `../data/philly311.duckdb`; override with `PHILLY311_RAW_DIR` and `PHILLY311_DB`. A full build on 1.6M records takes about 5 seconds.

### Tests

`dbt build` runs **111 data tests**; a failure stops the build before anything is exported.

- **Generic:** `not_null` (44), `unique` (15), `accepted_values` (7: status, quintiles, months), `relationships` (7: every case's district and tract exists in the boundary layers; every income row's tract exists), plus two small custom generic tests in `dbt/macros/generic_tests/`: `between` (27: proportions stay in 0–1, counts and CIs are non-negative) and `unique_combination` (7: the grain of each multi-key model, e.g. one row per `(lat, lon)` after the spatial join, so overlapping polygons can't duplicate cases).
- **Singular** (`dbt/tests/`): close time is never negative; KPI counts reconcile (info + instant + in-scope = total); no type-year has more than half its cases beating its own median (true by construction, so a failure means a broken join); source `status` agrees with the close time (severity `warn`, because it's the City's data).
- **Contracts:** all 11 mart tables declare every column's name and type. dbt checks the model's output against that before building it.
- **Parity** (`ingest/parity.py`, `tests/test_dbt_parity.py`): builds both the legacy SQL and dbt from the same raw files and compares every exported CSV byte for byte, plus `fct_cases` vs the legacy `cases` table row by row. On the full dataset: all 10 marts identical and all 1,603,331 case rows identical. CI runs it on a ~500-case fixture that includes time-zone, DST, same-second-tie and backlog-purge edge cases, and runs `dbt build` + `dbt docs generate` on the same fixture. No 311 data is downloaded in CI.

```sh
.venv/bin/python ingest/parity.py              # on data/raw (full dataset)
.venv/bin/python -m pytest tests               # on the fixture
```

### How it works (for interviews)

- **Sources** are the contract with the outside world: raw files exactly as ingested, declared in `_sources.yml` with descriptions and tests (e.g. `service_request_id` is unique in the raw data). Nothing in the project reads a file path directly; models call `{{ source('raw', 'cases') }}`.
- **Staging** is one model per source, and only does "make it usable": types, names, units, time zone, obvious junk to NULL. No joins, no business logic, no rows dropped. If the City renames a column, only one staging model changes.
- **Intermediate** models hold the business logic that marts share. Here that's the spatial join (done once per distinct point, 360k instead of 1.6M), the data-quality flags, and the "in scope" population with its citywide medians. They're not meant for end users.
- **Marts** are the shapes consumers need: `fct_cases` (one row per request) and one table per dashboard chart. They're materialized as tables because they're read often and are small.
- **`ref()` builds the DAG.** Because models reference each other with `ref()` instead of table names, dbt knows the dependency graph, builds in the right order, can run a subset (`-s +mart_kpis`), and generates the lineage in `dbt docs`.
- **Tests vs. contracts.** A *contract* is about **shape**: column names and types, checked before the table is built, so a renamed or retyped column fails fast instead of silently breaking the dashboard. A *test* is about **content**: a query that returns the bad rows after the table is built (nulls, duplicates, orphan keys, out-of-range values). You want both: a contract can't tell you a percentage is 140%, and a test won't catch a column that disappeared.
- **What the parity check caught.** The legacy SQL ran with the session time zone set to America/New_York, and quietly relied on it. Its "same spot within 7 days" duplicate rule subtracted time-zone-aware timestamps, which in that session counts calendar days, so a gap across the November DST change (7 days + 1 hour of real time) still counted as 7 days. The dbt project pins the session to UTC and does local-time conversion explicitly in staging. The first parity run differed by 3 apparent duplicates out of 85,194. Making the rule use local wall-clock time fixed it, and the fixture now has a DST case, a month-boundary case and a bulk purge that straddles UTC midnight, so CI would catch a regression. The row-by-row comparison also showed that the legacy build wasn't deterministic: when two same-type reports at the same spot share a timestamp to the second (13 such groups), which one got flagged as the duplicate could change between runs. The totals never changed. Both versions now break ties by request ID.

### Orchestration (optional)

[`orchestration/dagster_defs.py`](orchestration/dagster_defs.py) defines the pipeline as three [Dagster](https://dagster.io/) assets, `raw_files → dbt_models → dashboard_csvs`, with a nightly 6 am (Philadelphia) schedule. Each asset calls the same functions as the scripts above. It isn't part of `requirements.txt` or CI (`pip install -r orchestration/requirements.txt`, then `dagster dev -f orchestration/dagster_defs.py`). In production it would run as a Dagster deployment, or as an equivalent three-task Airflow DAG, on a small VM or a managed service, with the ingest step re-pulling recent months so new closures land, and a final step committing the CSVs so the Pages deploy picks them up.

## Verification

- Service-request IDs are unique, and per-year row counts match a `GROUP BY` on the live CARTO table.
- Three headline numbers were re-derived with independent queries run directly against the CARTO API (Postgres `percentile_disc`), outside the local pipeline:
  - total service requests: 695,140
  - medians for abandoned vehicles (250.08 days), street defects (29.33) and missed trash (4.76)
  - July 2025 missed-trash count: 9,076

  All matched exactly.
- The type-adjusted district and income-quintile figures were recomputed in pandas from scratch (separate median and quintile logic) and matched to four decimal places.
- Sample council-district assignments were checked against the City's own ArcGIS point-in-polygon query.

## Data sources & license

- **311 requests:** City of Philadelphia, [Philly311 Service and Information Requests](https://opendataphilly.org/datasets/311-service-and-information-requests/) via the CARTO SQL API (`public_cases_fc`). Published under the [OpenDataPhilly terms of use](https://opendataphilly.org/terms-of-use/).
- **Council districts (2024) and census tracts (2020):** City of Philadelphia ArcGIS open data.
- **Median household income by tract:** U.S. Census Bureau, ACS 2020–2024 5-year (B19013), via [Census Reporter](https://censusreporter.org/). Public domain.

The code is MIT licensed (see `LICENSE`).

## Caveats

- **Closed ≠ fixed.** Tickets are closed for referrals, "not found", scheduled inspections, and backlog purges. 80% of closed service requests have no closing note.
- **Bulk closures.** 5.2% of closed service requests were closed on a day when 500+ same-type cases closed at once, mostly months old (abandoned vehicles in October 2025; property maintenance in August 2024; street defects in December 2025). For those types, time to close partly measures when a cleanup happened.
- **Duplicates are barely labeled.** Only 335 are marked "Duplicate Request". A same-type, same-spot (~10 m), within-7-days heuristic flags 12% as apparent duplicates. These are kept in, not removed.
- **Geography.** 2024 council district boundaries are applied to 2023 too. 0.8% of service requests have no usable location. 33 of 408 tracts have suppressed income estimates and are excluded from the income analysis.
- **311 measures reporting, not need.** Reporting rates differ by neighborhood.
- **Not causal.** The equity comparisons control for request type and year only. Differences in the work itself, the crew or district, and duplicate rates within a type are not controlled for.
- **Live data.** The City keeps updating the source. A later re-run will pick up new closures, especially for 2025 requests.
