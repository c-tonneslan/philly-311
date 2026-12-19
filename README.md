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
                       sql/build_db.sql ────┤  DuckDB: typed timestamps, spatial joins,
                                            │  data-quality flags (window functions)
                       sql/marts/*.sql  ────┘  one query per chart ──► dashboard/src/data/*.csv
                                                                              │
                                             Observable Framework (static) ◄──┘ ──► GitHub Pages
```

- **SQL does the analysis.** `sql/build_db.sql` and `sql/marts/` use CTEs, window functions (`lag` for repeat reports at the same location, `rank`, `ntile` for income quintiles, `count/median OVER` for spotting bulk closures) and DuckDB spatial point-in-polygon joins.
- **Open cases aren't dropped.** They're treated as "not closed yet" (an infinite duration). Every case has at least 350 days of follow-up, so any percentile under 350 days is exact. Anything higher is reported as "> 350 days".
- **The type-adjusted metric:** the share of an area's requests closed faster than the citywide median for the same request type and year. 50% means the area is treated like the city as a whole. No model is required, and it's easy to explain.
- **The dashboard build never calls the API.** CI builds from the committed mart CSVs (~60 KB).

## Reproduce

```sh
git clone https://github.com/c-tonneslan/philly-311 && cd philly-311
python -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python ingest/ingest.py      # ~2 min; ~60 MB Parquet in data/raw/
.venv/bin/python ingest/build_db.py    # builds data/philly311.duckdb and dashboard/src/data/*.csv
cd dashboard && npm ci && npm run dev  # http://127.0.0.1:3000
```

Explore the database directly with `duckdb data/philly311.duckdb` and query the `cases`, `scoped`, `scoped_adj` and `mart_*` tables.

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
