"""Check that the dbt models reproduce the legacy SQL build exactly.

Builds both pipelines from the same raw files into a scratch directory:

  legacy:  sql/build_db.sql + sql/marts/*.sql   (ingest/build_db.py)
  dbt:     dbt build + export                   (ingest/build_dbt.py)

then compares
  * every exported mart CSV, byte for byte (this is what the dashboard reads)
  * the legacy `cases` table against dbt's `fct_cases`, row for row, on every
    legacy column

Usage:  python ingest/parity.py [--root DIR]    (DIR must contain data/raw/;
                                                 defaults to the repo root)
Exits non-zero on any difference.
"""

from __future__ import annotations

import argparse
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

import duckdb
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_db  # noqa: E402
import build_dbt  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]


@dataclass
class Result:
    name: str
    rows: int
    identical: bool
    detail: str = ""


def build_both(root: Path, work: Path) -> dict[str, Path]:
    paths = {
        "legacy_db": work / "legacy.duckdb", "legacy_out": work / "legacy_marts",
        "dbt_db": work / "dbt.duckdb", "dbt_out": work / "dbt_marts",
    }
    print("== legacy build (sql/build_db.sql) ==")
    build_db.main(root=root, db=paths["legacy_db"], out=paths["legacy_out"])
    print("== dbt build ==")
    build_dbt.run_dbt(["build"], raw=root / "data" / "raw", db=paths["dbt_db"], scratch=work)
    build_dbt.export(paths["dbt_db"], paths["dbt_out"])
    return paths


def compare_marts(legacy_out: Path, dbt_out: Path) -> list[Result]:
    results = []
    legacy = sorted(p.name for p in legacy_out.glob("*.csv"))
    ours = sorted(p.name for p in dbt_out.glob("*.csv"))
    for missing in sorted(set(legacy) ^ set(ours)):
        results.append(Result(missing, 0, False, "only in one build"))
    for name in sorted(set(legacy) & set(ours)):
        a, b = (legacy_out / name).read_bytes(), (dbt_out / name).read_bytes()
        rows = max(a.count(b"\n") - 1, 0)
        if a == b:
            results.append(Result(name, rows, True))
            continue
        da, db_ = pd.read_csv(legacy_out / name), pd.read_csv(dbt_out / name)
        if list(da.columns) != list(db_.columns):
            detail = f"columns differ: {list(da.columns)} vs {list(db_.columns)}"
        elif len(da) != len(db_):
            detail = f"row count {len(da)} vs {len(db_)}"
        else:
            diff = da.compare(db_)
            detail = f"{len(diff)} rows differ, e.g.\n{diff.head(3)}"
        results.append(Result(name, rows, False, detail))
    return results


def compare_cases(legacy_db: Path, dbt_db: Path) -> Result:
    con = duckdb.connect()
    con.execute("LOAD spatial")
    con.execute(f"ATTACH '{legacy_db}' AS l (READ_ONLY)")
    con.execute(f"ATTACH '{dbt_db}' AS d (READ_ONLY)")
    cols = ", ".join(c for (c,) in con.execute(
        "SELECT column_name FROM duckdb_columns() WHERE database_name = 'l' "
        "AND table_name = 'cases' ORDER BY column_index").fetchall())
    only_legacy = con.execute(
        f"SELECT count(*) FROM (SELECT {cols} FROM l.cases EXCEPT ALL "
        f"SELECT {cols} FROM d.fct_cases)").fetchone()[0]
    only_dbt = con.execute(
        f"SELECT count(*) FROM (SELECT {cols} FROM d.fct_cases EXCEPT ALL "
        f"SELECT {cols} FROM l.cases)").fetchone()[0]
    rows = con.execute("SELECT count(*) FROM l.cases").fetchone()[0]
    con.close()
    ok = only_legacy == 0 and only_dbt == 0
    detail = "" if ok else f"{only_legacy} rows only in legacy, {only_dbt} only in dbt"
    return Result("cases vs fct_cases", rows, ok, detail)


def check(root: Path, work: Path) -> list[Result]:
    paths = build_both(root, work)
    results = compare_marts(paths["legacy_out"], paths["dbt_out"])
    results.append(compare_cases(paths["legacy_db"], paths["dbt_db"]))
    return results


def report(results: list[Result]) -> bool:
    print("\n== parity: legacy SQL vs dbt ==")
    for r in results:
        print(f"  {'OK  ' if r.identical else 'DIFF'}  {r.name:<32} {r.rows:>9,} rows"
              + (f"\n        {r.detail}" if r.detail else ""))
    ok = all(r.identical for r in results)
    print("PARITY HOLDS" if ok else "PARITY FAILED")
    return ok


def main() -> None:
    p = argparse.ArgumentParser(description="Compare legacy SQL marts with dbt marts.")
    p.add_argument("--root", type=Path, default=ROOT, help="directory containing data/raw/")
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="philly311-parity-") as tmp:
        ok = report(check(a.root.resolve(), Path(tmp)))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
