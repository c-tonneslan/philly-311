"""Build data/philly311.duckdb with dbt and export the dashboard marts.

Pipeline:  ingest/ingest.py  ->  this script  ->  dashboard/src/data/*.csv

1. `dbt build` in dbt/: runs every model and every test in DAG order. A
   failing test or contract stops the build, so nothing gets exported.
2. Copies each mart_<name> table to dashboard/src/data/<name>.csv.

Usage:  python ingest/build_dbt.py [--raw DIR] [--db FILE] [--out DIR]
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
DBT_DIR = ROOT / "dbt"
RAW = ROOT / "data" / "raw"
DB = ROOT / "data" / "philly311.duckdb"
OUT = ROOT / "dashboard" / "src" / "data"


def run_dbt(args: list[str], raw: Path = RAW, db: Path = DB, scratch: Path | None = None) -> None:
    """Run a dbt command (e.g. ["build"]) against the given raw dir and DuckDB file.

    Runs in a subprocess so dbt's DuckDB connection is fully closed before the
    export opens the file. `scratch` redirects dbt's target/ and logs/ (the
    tests use it so they don't share state with a developer's dbt/target).
    """
    env = {**os.environ,
           "PHILLY311_RAW_DIR": str(Path(raw).resolve()),
           "PHILLY311_DB": str(Path(db).resolve())}
    cli = [sys.executable, "-m", "dbt.cli.main", *args,
           "--project-dir", str(DBT_DIR), "--profiles-dir", str(DBT_DIR)]
    if scratch is not None:
        cli += ["--target-path", str(Path(scratch) / "target"),
                "--log-path", str(Path(scratch) / "logs")]
    if subprocess.run(cli, env=env).returncode != 0:
        raise RuntimeError(f"dbt {' '.join(args)} failed (see output above)")


def export(db: Path = DB, out: Path = OUT) -> list[str]:
    """Write every mart_<name> table to <out>/<name>.csv. Returns the names."""
    out.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(str(db), read_only=True)
    try:
        tables = [t for (t,) in con.execute(
            "SELECT table_name FROM information_schema.tables "
            "WHERE table_schema = 'main' AND table_type = 'BASE TABLE' "
            "AND table_name LIKE 'mart\\_%' ESCAPE '\\' ORDER BY 1").fetchall()]
        for t in tables:
            name = t.removeprefix("mart_")
            con.execute(f"COPY {t} TO '{out / (name + '.csv')}' (HEADER)")
            rows = con.execute(f"SELECT count(*) FROM {t}").fetchone()[0]
            print(f"  mart {name}: {rows} rows")
    finally:
        con.close()
    return [t.removeprefix("mart_") for t in tables]


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--raw", type=Path, default=RAW, help="folder written by ingest.py")
    p.add_argument("--db", type=Path, default=DB, help="DuckDB file dbt builds into")
    p.add_argument("--out", type=Path, default=OUT, help="where the mart CSVs go")
    a = p.parse_args()
    run_dbt(["build"], raw=a.raw, db=a.db)
    print(f"exporting marts to {a.out} ...")
    export(a.db, a.out)


if __name__ == "__main__":
    main()
