"""Run the real build_db.sql and every mart against a tiny fixture.

The fixture (tests/fixture_data.py) stands in for data/raw/: two council
districts and two census tracts drawn as rectangles over Philadelphia, a
tract-income CSV, and eight 311 cases picked to hit each cleaning rule.
Nothing here downloads 311 data. (DuckDB does fetch its `spatial` extension
on first use.)
"""

import shutil
from pathlib import Path

import duckdb
import pandas as pd
import pytest

import build_db
from fixture_data import write_raw

REPO = Path(__file__).resolve().parents[1]


@pytest.fixture(scope="module")
def built(tmp_path_factory):
    root = tmp_path_factory.mktemp("repo")
    shutil.copytree(REPO / "sql", root / "sql")
    write_raw(root / "data" / "raw")

    mp = pytest.MonkeyPatch()
    mp.chdir(root)  # build_db.main() chdirs to ROOT; undo that afterwards
    mp.setattr(build_db, "ROOT", root)
    mp.setattr(build_db, "DB", root / "data" / "philly311.duckdb")
    mp.setattr(build_db, "OUT", root / "out")
    build_db.main()
    mp.undo()
    con = duckdb.connect(str(root / "data" / "philly311.duckdb"), read_only=True)
    yield root, con
    con.close()


def test_every_mart_is_exported(built):
    root, _ = built
    marts = sorted(p.stem for p in (REPO / "sql" / "marts").glob("*.sql"))
    exported = sorted(p.stem for p in (root / "out").glob("*.csv"))
    assert exported == marts
    for name in marts:  # same columns the dashboard reads from the committed CSVs
        committed = REPO / "dashboard" / "src" / "data" / f"{name}.csv"
        assert list(pd.read_csv(root / "out" / f"{name}.csv").columns) == \
            list(pd.read_csv(committed).columns), name


def test_case_flags(built):
    _, con = built
    df = con.execute("SELECT * FROM cases ORDER BY service_request_id").df().set_index(
        "service_request_id")
    assert df["is_info_request"].tolist() == [False] * 4 + [True] + [False] * 3
    assert df.loc[4, "closed_instantly"] and not df.loc[6, "closed_instantly"]
    assert df.loc[6, "is_open"]
    # only case 2 repeats an earlier same-type request at the same spot
    # (the first request at a spot has no predecessor, so the flag is NULL)
    dup = df["apparent_duplicate"].astype("boolean").fillna(False).tolist()
    assert dup == [False, True] + [False] * 6
    assert df.loc[2, "noted_duplicate"]
    assert df["in_scope"].sum() == 6  # drops the info request and the instant close
    assert df.loc[1, "days_to_close"] == pytest.approx(2.0)


def test_spatial_joins(built):
    _, con = built
    df = con.execute(
        "SELECT service_request_id, district, geoid FROM cases ORDER BY 1").df()
    assert df["district"].fillna(0).astype(int).tolist() == [1, 1, 2, 2, 0, 1, 0, 2]
    assert df["geoid"].fillna("").tolist() == [
        "42101000100", "42101000100", "42101000200", "42101000200",
        "", "42101000100", "", "42101000200",
    ]
    income = dict(con.execute("SELECT geoid, median_hh_income FROM tract_income").fetchall())
    assert income == {"42101000100": 40000, "42101000200": None}


def test_kpis(built):
    root, _ = built
    k = pd.read_csv(root / "out" / "kpis.csv").iloc[0]
    assert k["total_requests"] == 8
    assert k["info_requests"] == 1
    assert k["instant_closes"] == 1
    assert k["service_requests"] == 6
    assert k["open_service_requests"] == 1
    assert k["min_followup_days"] == 365
    assert str(k["snapshot_date"]) == "2025-06-01"
