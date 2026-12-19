"""Optional: the pipeline as three Dagster assets on a nightly schedule.

    raw_files  ->  dbt_models  ->  dashboard_csvs
    ingest.py      dbt build       export mart_* to CSV

Not needed to build the project, and not installed by requirements.txt:

    pip install -r orchestration/requirements.txt
    dagster dev -f orchestration/dagster_defs.py      # UI at http://127.0.0.1:3000

Each asset just calls the same functions the command-line scripts use, so
there is one implementation of each step. If `dbt build` fails a test, the
export asset never runs and yesterday's CSVs stay in place.
"""

import sys
from pathlib import Path

import dagster as dg

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "ingest"))
import build_dbt  # noqa: E402
import ingest  # noqa: E402


@dg.asset(description="311 Parquet, district/tract GeoJSON and ACS income in data/raw/.")
def raw_files() -> None:
    ingest.main()


@dg.asset(deps=[raw_files], description="`dbt build`: every model and test in dbt/.")
def dbt_models() -> None:
    build_dbt.run_dbt(["build"])


@dg.asset(deps=[dbt_models], description="mart_* tables exported to dashboard/src/data/*.csv.")
def dashboard_csvs() -> None:
    build_dbt.export()


refresh = dg.define_asset_job("refresh", selection=dg.AssetSelection.all())

defs = dg.Definitions(
    assets=[raw_files, dbt_models, dashboard_csvs],
    jobs=[refresh],
    schedules=[dg.ScheduleDefinition(
        job=refresh, cron_schedule="0 6 * * *", execution_timezone="America/New_York")],
)
