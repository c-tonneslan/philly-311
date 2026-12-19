"""Legacy build: plain SQL scripts, no dbt.

The dashboard CSVs now come from the dbt project (see ingest/build_dbt.py).
This script is kept as the reference implementation that the dbt models are
checked against (ingest/parity.py), so by default it writes to separate
outputs and never touches dashboard/src/data/.

1. Runs sql/build_db.sql to create the cleaned `cases` table.
2. Runs every sql/marts/*.sql file; each must be a single SELECT whose result
   is saved as table mart_<name> and exported to <out>/<name>.csv.
"""

import os
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
SQL = ROOT / "sql"
DB = ROOT / "data" / "philly311_legacy.duckdb"
OUT = ROOT / "data" / "legacy_marts"


def main(root: Path | None = None, db: Path | None = None, out: Path | None = None) -> None:
    """Build from <root>/data/raw/ (build_db.sql uses paths relative to root)."""
    root, db, out = Path(root or ROOT), Path(db or DB), Path(out or OUT)
    con = duckdb.connect(str(db))
    con.execute("SET TimeZone = 'America/New_York'")
    cwd = os.getcwd()
    os.chdir(root)
    try:
        print("building cases table ...")
        con.execute((SQL / "build_db.sql").read_text())
        n = con.execute("SELECT count(*) FROM cases").fetchone()[0]
        print(f"  cases: {n:,} rows")

        out.mkdir(parents=True, exist_ok=True)
        for f in sorted((SQL / "marts").glob("*.sql")):
            name = f.stem
            query = f.read_text().rstrip().rstrip(";")
            con.execute(f"CREATE OR REPLACE TABLE mart_{name} AS {query}")
            con.execute(f"COPY mart_{name} TO '{out / (name + '.csv')}' (HEADER)")
            rows = con.execute(f"SELECT count(*) FROM mart_{name}").fetchone()[0]
            print(f"  mart {name}: {rows} rows")
    finally:
        os.chdir(cwd)
        con.close()


if __name__ == "__main__":
    main()
