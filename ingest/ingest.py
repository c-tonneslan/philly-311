"""Reproducible ingest for the philly-311 dashboard.

Pulls Philadelphia 311 service requests (calendar years 2023-2025) from the
City's CARTO SQL API, plus two reference layers:

  * 2024 City Council district boundaries (City of Philadelphia ArcGIS)
  * 2020 census tract boundaries (City of Philadelphia ArcGIS)
  * ACS 5-year median household income by tract (via Census Reporter API)

Everything lands in data/raw/ as Parquet/GeoJSON, then the dbt project in dbt/
turns it into data/philly311.duckdb (python ingest/build_dbt.py). Re-running
skips files that already exist; pass --force to re-download.

Usage:  python ingest/ingest.py [--force]
"""

from __future__ import annotations

import io
import json
import sys
import time
from pathlib import Path

import pandas as pd
import requests

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
CARTO = "https://phl.carto.com/api/v2/sql"
ARCGIS = "https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services"
YEARS = [2023, 2024, 2025]

COLUMNS = [
    "service_request_id",
    "status",
    "status_notes",
    "service_name",
    "service_code",
    "agency_responsible",
    "requested_datetime",
    "updated_datetime",
    "expected_datetime",
    "closed_datetime",
    "zipcode",
    "lat",
    "lon",
]

FORCE = "--force" in sys.argv
session = requests.Session()
session.headers["User-Agent"] = "philly-311-dashboard (portfolio project)"


def get(url: str, **kw) -> requests.Response:
    for attempt in range(5):
        try:
            r = session.get(url, timeout=300, **kw)
            r.raise_for_status()
            return r
        except requests.RequestException as e:
            wait = 2**attempt * 5
            print(f"  retry {attempt + 1} after error: {e} (sleep {wait}s)")
            time.sleep(wait)
    raise RuntimeError(f"failed: {url}")


def pull_month(year: int, month: int) -> Path:
    out = RAW / "cases" / f"{year}-{month:02d}.parquet"
    if out.exists() and not FORCE:
        return out
    start = f"{year}-{month:02d}-01"
    end = f"{year + (month == 12)}-{(month % 12) + 1:02d}-01"
    sql = (
        f"SELECT {', '.join(COLUMNS)} FROM public_cases_fc "
        # Month boundaries in Philadelphia local time, not UTC.
        f"WHERE requested_datetime >= ('{start}'::timestamp AT TIME ZONE 'America/New_York') "
        f"AND requested_datetime < ('{end}'::timestamp AT TIME ZONE 'America/New_York')"
    )
    r = get(CARTO, params={"q": sql, "format": "csv"})
    df = pd.read_csv(io.StringIO(r.text), dtype={"zipcode": "string", "status_notes": "string"})
    out.parent.mkdir(parents=True, exist_ok=True)
    df.to_parquet(out, index=False)
    print(f"  {year}-{month:02d}: {len(df):,} rows")
    return out


def pull_geojson(layer: str, fields: str, name: str) -> None:
    out = RAW / f"{name}.geojson"
    if out.exists() and not FORCE:
        return
    r = get(
        f"{ARCGIS}/{layer}/FeatureServer/0/query",
        params={"where": "1=1", "outFields": fields, "outSR": 4326, "f": "geojson"},
    )
    gj = r.json()
    out.write_text(json.dumps(gj))
    print(f"  {name}: {len(gj['features'])} features")


def pull_income() -> None:
    out = RAW / "tract_income.csv"
    if out.exists() and not FORCE:
        return
    r = get(
        "https://api.censusreporter.org/1.0/data/show/latest",
        params={"table_ids": "B19013,B01003", "geo_ids": "140|05000US42101"},
    )
    d = r.json()
    rows = []
    for geoid, tables in d["data"].items():
        rows.append(
            {
                "geoid": geoid.split("US")[1],  # 11-digit state+county+tract
                "median_hh_income": tables["B19013"]["estimate"]["B19013001"],
                "median_hh_income_moe": tables["B19013"]["error"]["B19013001"],
                "population": tables["B01003"]["estimate"]["B01003001"],
            }
        )
    df = pd.DataFrame(rows)
    df["acs_release"] = d["release"]["id"]
    df.to_csv(out, index=False)
    print(f"  tract income ({d['release']['name']}): {len(df)} tracts")


def main() -> None:
    RAW.mkdir(parents=True, exist_ok=True)
    print("311 cases from CARTO (public_cases_fc):")
    for y in YEARS:
        for m in range(1, 13):
            pull_month(y, m)
    print("Reference layers:")
    pull_geojson("Council_Districts_2024", "district", "council_districts_2024")
    pull_geojson("Census_Tracts_2020", "GEOID", "census_tracts_2020")
    pull_income()
    print("Done. Next: python ingest/build_dbt.py  (dbt build + export the dashboard CSVs)")


if __name__ == "__main__":
    main()
