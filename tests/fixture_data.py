"""Tiny synthetic stand-in for data/raw/, shared by the tests and CI.

Two council districts and two census tracts drawn as rectangles over
Philadelphia, a tract-income CSV, and a handful of 311 cases picked to hit each
cleaning rule. `EDGE_CASES` adds cases that only behave correctly if calendar
logic uses Philadelphia local time (a month boundary, a DST change, a bulk
close that straddles UTC midnight), a same-second tie, and a 505-case backlog
purge.

    python tests/fixture_data.py OUT_DIR [--extended]

writes OUT_DIR/data/raw/... (the layout ingest/ingest.py produces).
"""

import json
import sys
from pathlib import Path

import pandas as pd

WEST = (-75.25, -75.15)
EAST = (-75.15, -75.05)
LAT = (39.90, 40.05)


def _rect(lons, props):
    (x0, x1), (y0, y1) = lons, LAT
    ring = [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]
    return {"type": "Feature", "properties": props,
            "geometry": {"type": "Polygon", "coordinates": [ring]}}


def _case(i, service, requested, closed, lat=None, lon=None, notes=None):
    return {
        "service_request_id": i, "status": "Closed" if closed else "Open",
        "status_notes": notes, "service_name": service, "service_code": "X",
        "agency_responsible": "Streets Department",
        "requested_datetime": requested, "updated_datetime": None,
        "expected_datetime": None, "closed_datetime": closed,
        "zipcode": "19104", "lat": lat, "lon": lon,
    }


W, E = (39.95, -75.20), (39.95, -75.10)  # a point in each district/tract
CASES = [
    _case(1, "Pothole", "2024-01-02T14:00:00Z", "2024-01-04T14:00:00Z", *W),
    _case(2, "Pothole", "2024-01-05T14:00:00Z", "2024-01-15T14:00:00Z", *W,
          notes="Duplicate Request"),                    # same spot 3 days later
    _case(3, "Pothole", "2024-02-01T14:00:00Z", "2024-02-11T14:00:00Z", *E),
    _case(4, "Rubbish/Recyclable Material Collection",
          "2024-03-01T14:00:00Z", "2024-03-01T14:00:30Z", *E),  # closed in 30 s
    _case(5, "Information Request", "2024-03-02T14:00:00Z", "2024-03-02T14:05:00Z"),
    _case(6, "Rubbish/Recyclable Material Collection",
          "2024-04-01T14:00:00Z", None, *W),             # still open
    _case(7, "Graffiti Removal", "2024-05-01T14:00:00Z", "2024-05-03T14:00:00Z",
          0.0, 0.0),                                     # bogus coordinates
    _case(8, "Graffiti Removal", "2024-06-01T14:00:00Z", "2025-06-01T14:00:00Z", *E),
]

E2 = (40.00, -75.10)
EDGE_CASES = [
    # 10 pm on Feb 29 in Philadelphia, but already March 1 in UTC.
    _case(101, "Pothole", "2024-03-01T03:00:00Z", "2024-03-05T03:00:00Z", *E2),
    # Same spot one week apart across the November DST change: 7 calendar
    # days, but 7 days + 1 hour of elapsed time.
    _case(102, "Graffiti Removal", "2024-11-02T16:00:00Z", "2024-11-04T16:00:00Z", *E2),
    _case(103, "Graffiti Removal", "2024-11-09T17:00:00Z", "2024-11-12T17:00:00Z", *E2),
    # Two reports of the same thing in the same second: the tie is broken by
    # ID, so 105 (not 104) is the apparent duplicate on every run.
    _case(105, "Illegal Dumping", "2024-07-01T15:00:00Z", "2024-07-03T15:00:00Z", *E2),
    _case(104, "Illegal Dumping", "2024-07-01T15:00:00Z", "2024-07-03T15:00:00Z", *E2),
]
# A backlog purge: 505 months-old abandoned vehicles closed on Oct 29, 2024
# (local). 495 close at 10 pm local, which is already Oct 30 in UTC, so the
# day only reaches the 500-close threshold when dates are local.
for _i in range(505):
    _closed = "2024-10-30T02:00:00Z" if _i < 495 else "2024-10-29T15:00:00Z"
    EDGE_CASES.append(_case(
        1000 + _i, "Abandoned Vehicle", f"2024-01-{1 + _i % 28:02d}T15:00:00Z", _closed,
        39.92 + (_i % 50) * 0.002, -75.12))


def write_raw(raw, cases=CASES) -> Path:
    """Write the fixture files into `raw` (a data/raw directory)."""
    raw = Path(raw)
    (raw / "cases").mkdir(parents=True, exist_ok=True)

    def fc(*features):
        return json.dumps({"type": "FeatureCollection", "features": list(features)})

    (raw / "council_districts_2024.geojson").write_text(
        fc(_rect(WEST, {"district": "1"}), _rect(EAST, {"district": "2"})))
    (raw / "census_tracts_2020.geojson").write_text(
        fc(_rect(WEST, {"GEOID": "42101000100"}), _rect(EAST, {"GEOID": "42101000200"})))
    pd.DataFrame({
        "geoid": ["42101000100", "42101000200"],
        # Floats, as ingest.py writes them. -666666666 is Census "suppressed".
        "median_hh_income": [40000.0, -666666666.0],
        "median_hh_income_moe": [5000.0, -222222222.0],
        "population": [3000.0, 2500.0],
        "acs_release": ["acs2023_5yr"] * 2,
    }).to_csv(raw / "tract_income.csv", index=False)
    pd.DataFrame(cases).astype({"zipcode": "string", "status_notes": "string"}).to_parquet(
        raw / "cases" / "2024-01.parquet", index=False)
    return raw


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        sys.exit(__doc__)
    cases = CASES + EDGE_CASES if "--extended" in sys.argv else CASES
    out = write_raw(Path(args[0]) / "data" / "raw", cases)
    print(f"wrote {len(cases)} fixture cases to {out}")
