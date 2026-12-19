"""dbt models vs the legacy SQL build, on the fixture.

Builds both pipelines from tests/fixture_data.py (base cases plus the
time-zone, DST, tie and bulk-close edge cases) and requires every exported mart
CSV to be byte-identical and `fct_cases` to match the legacy `cases` table row
for row. Also spot-checks that the edge cases land where local time says they
should, so the parity isn't passing on data too simple to tell.
"""

from pathlib import Path

import duckdb
import pytest

import parity
from fixture_data import CASES, EDGE_CASES, write_raw


@pytest.fixture(scope="module")
def results(tmp_path_factory):
    root = tmp_path_factory.mktemp("raw")
    write_raw(root / "data" / "raw", CASES + EDGE_CASES)
    work = tmp_path_factory.mktemp("work")
    res = parity.check(root, work)
    parity.report(res)
    return res, work


def test_every_mart_is_byte_identical(results):
    res, _ = results
    marts = [r for r in res if r.name.endswith(".csv")]
    expected = sorted(p.stem + ".csv" for p in (Path(parity.ROOT) / "sql" / "marts").glob("*.sql"))
    assert sorted(r.name for r in marts) == expected
    bad = {r.name: r.detail for r in marts if not r.identical}
    assert not bad, bad


def test_fct_cases_matches_legacy_cases(results):
    res, _ = results
    (cases,) = [r for r in res if r.name == "cases vs fct_cases"]
    assert cases.rows == len(CASES) + len(EDGE_CASES)
    assert cases.identical, cases.detail


def test_edge_cases_use_local_time(results):
    _, work = results
    con = duckdb.connect(str(work / "dbt.duckdb"), read_only=True)
    row = dict(con.execute(
        "SELECT service_request_id, req_month::VARCHAR FROM fct_cases "
        "WHERE service_request_id = 101").fetchall())
    assert row == {101: "2024-02-01"}  # 10 pm Feb 29 local, Mar 1 UTC
    dup = con.execute(
        "SELECT apparent_duplicate FROM fct_cases WHERE service_request_id = 103").fetchone()[0]
    assert dup  # 7 calendar days across the DST change
    tie = dict(con.execute(
        "SELECT service_request_id, apparent_duplicate FROM fct_cases "
        "WHERE service_request_id IN (104, 105)").fetchall())
    assert tie == {104: None, 105: True}  # same-second tie broken by ID
    bulk = con.execute(
        "SELECT count(*) FILTER (WHERE bulk_closed) FROM fct_cases "
        "WHERE service_name = 'Abandoned Vehicle'").fetchone()[0]
    assert bulk == 505  # the purge day only reaches 500 closes in local dates
    con.close()
