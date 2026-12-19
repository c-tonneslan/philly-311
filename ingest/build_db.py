"""Build data/philly311.duckdb and export dashboard marts.

1. Runs sql/build_db.sql to create the cleaned `cases` table.
2. Runs every sql/marts/*.sql file; each must be a single SELECT whose result
   is written to dashboard/sources/philly311/<name>.csv for Evidence.
"""

from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
DB = ROOT / "data" / "philly311.duckdb"
OUT = ROOT / "dashboard" / "src" / "data"


def main() -> None:
    con = duckdb.connect(str(DB))
    con.execute("SET TimeZone = 'America/New_York'")
    import os

    os.chdir(ROOT)
    print("building cases table ...")
    con.execute((ROOT / "sql" / "build_db.sql").read_text())
    n = con.execute("SELECT count(*) FROM cases").fetchone()[0]
    print(f"  cases: {n:,} rows")

    OUT.mkdir(parents=True, exist_ok=True)
    for f in sorted((ROOT / "sql" / "marts").glob("*.sql")):
        name = f.stem
        con.execute(f"CREATE OR REPLACE TABLE mart_{name} AS {f.read_text().rstrip().rstrip(';')}")
        con.execute(f"COPY mart_{name} TO '{OUT / (name + '.csv')}' (HEADER)")
        rows = con.execute(f"SELECT count(*) FROM mart_{name}").fetchone()[0]
        print(f"  mart {name}: {rows} rows")


if __name__ == "__main__":
    main()
