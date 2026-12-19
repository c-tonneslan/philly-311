---
title: Methods & caveats
---

```js
import {SQL, pct, pct1, int} from "./components/style.js";
const kpis = (await FileAttachment("data/kpis.csv").csv({typed: true}))[0];
const dq = await FileAttachment("data/data_quality.csv").csv({typed: true});
const types = await FileAttachment("data/type_stats.csv").csv({typed: true});
```

# Methods & caveats

Where the numbers come from, how they're defined, and what to watch out for.

## Data

- **311 requests:** City of Philadelphia, [Philly311 Service and Information Requests](https://opendataphilly.org/datasets/311-service-and-information-requests/), queried from the City's CARTO SQL API (table `public_cases_fc`). Covers requests opened from ${kpis.first_request_date.toISOString().slice(0, 10)} to ${kpis.last_request_date.toISOString().slice(0, 10)} (Philadelphia time). The snapshot reflects closures through ${kpis.snapshot_date.toISOString().slice(0, 10)}.
- **Council districts:** City of Philadelphia, Council Districts (2024 boundaries).
- **Census tracts & income:** 2020 census tract boundaries (City of Philadelphia); median household income (table B19013) from the ACS 2020–2024 5-year estimates, retrieved through the Census Reporter API.

Philadelphia publishes its open data for public use. See the [OpenDataPhilly terms](https://opendataphilly.org/terms-of-use/). ACS data is public domain.

## Pipeline

1. `ingest/ingest.py` downloads each month from the CARTO API into Parquet (one file per month, so re-runs are cheap), plus the boundary and income files.
2. A [dbt](https://docs.getdbt.com/) project (`dbt/`) builds a DuckDB database: staging models type the timestamps and convert them to Philadelphia time; intermediate models assign each request to a council district and census tract (point-in-polygon with DuckDB's spatial extension) and compute the data-quality flags with window functions. 111 data tests run on every build.
3. One mart model per chart (`dbt/models/marts/`) produces the small CSVs this site is built from. The site never calls the API.

## Definitions

- **Service request:** any 311 record except *Information Request*. Those are call-center questions ("what day is trash pickup?"), ${pct(kpis.info_requests / kpis.total_requests)} of all records, and 95% of them are closed within a minute.
- **Time to close:** `closed_datetime − requested_datetime`. Closing a ticket isn't always the same as fixing the problem (see caveats).
- **Open cases:** these are counted as *not closed yet* rather than dropped. Dropping them would make slow request types look faster. Every request in the data has at least **${kpis.min_followup_days} days** of follow-up, so any median or percentile under ${kpis.min_followup_days} days is exact. Values above that could still change as old cases close, so they are shown as "> 350 days".
- **Type-adjusted comparison:** for each request type and year we compute the citywide median time to close. Each request scores 1 if it closed faster than that median, otherwise 0 (open cases score 0). Averaging the scores for an area gives the share of its requests handled faster than typical for their type. 50% is the citywide norm by construction. This controls for request mix without needing a model.
- **Income quintiles:** the ${int(408 - 33)} Philadelphia census tracts with a published income estimate are split into five groups of 75. The other 33 tracts (parks, the airport, institutional tracts) have suppressed estimates and are excluded from the income analysis.

## Data-quality checks

```js
display(html`<table class="dq">
  <thead><tr><th>Check</th><th>Records</th><th>Out of</th><th>Share</th></tr></thead>
  <tbody>${dq.map((d) => html`<tr><td>${d.issue}</td><td>${int(d.cases)}</td><td>${int(d.denominator)}</td><td>${pct1(d.pct)}</td></tr>`)}</tbody>
</table>`)
```

<a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_data_quality.sql">SQL</a>

## Caveats

- **Closed ≠ fixed.** Tickets can be closed because the request was referred to another agency, the problem couldn't be found, an inspection was scheduled, or a backlog was cleared. About 80% of closed service requests have no closing note, so we usually can't tell which.
- **Bulk closures.** On October 29 and 31, 2025, more than 20,000 abandoned-vehicle requests were closed at once, most of them many months old. Smaller backlog purges hit property maintenance (August 2024), street defects (December 2025) and street trees (February 2024). For those types, "time to close" partly reflects when a cleanup happened. ${pct(types.find((d) => d.service_name === "Abandoned Vehicle").pct_bulk_closed)} of abandoned-vehicle requests were closed in a bulk purge.
- **Duplicates.** Only ${int(dq.find((d) => d.sort === 5).cases)} service requests are explicitly marked "Duplicate Request". A rough heuristic (same type at the same spot, within about 10 m, within 7 days of an earlier request) flags ${pct(dq.find((d) => d.sort === 6).pct)} as apparent duplicates. These are kept in the analysis: they're real reports, and how quickly duplicates are closed is part of the service residents experience.
- **Instant closes.** ${int(dq.find((d) => d.sort === 2).cases)} service requests closed within a minute of opening. They're probably data-entry corrections or call-center resolutions, and they are excluded from every timing statistic.
- **Geography.** 2024 council district boundaries are applied to all three years, including 2023, before the new map took effect. ${pct1(1 - kpis.pct_geocoded)} of service requests have no usable location and appear only in citywide figures.
- **Reporting isn't need.** 311 volume shows who calls, not where problems are. Neighborhoods differ in how often residents report issues and in how many duplicate reports they file, and both can affect closure times.
- **Correlation, not causation.** The equity comparisons hold request type constant and nothing else. They describe differences; they don't explain them.
- **The data is live.** The City updates the dataset continuously. Re-running the ingest later will pick up closures that happened after this snapshot, and medians for 2025 requests in particular may shift.

## Reproduce

```sh
git clone https://github.com/c-tonneslan/philly-311 && cd philly-311
python -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python ingest/ingest.py      # ~2 min, ~60 MB of Parquet
.venv/bin/python ingest/build_dbt.py   # dbt build → data/philly311.duckdb + mart CSVs
cd dashboard && npm ci && npm run dev
```

<style>
table.dq { max-width: 860px; }
table.dq td:not(:first-child), table.dq th:not(:first-child) { text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
</style>
