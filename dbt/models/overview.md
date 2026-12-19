{% docs __overview__ %}
# philly-311 data models

How fast does Philadelphia close 311 requests, and does it depend on where you live?

- **Sources** (`raw.*`): the Parquet and GeoJSON/CSV files written by `ingest/ingest.py`, read in place by DuckDB.
- **Staging** (`stg_*`): one model per source. Typing, trimming, UTC to Philadelphia time, nulling bad coordinates and Census sentinels.
- **Intermediate** (`int_*`): spatial point-in-polygon joins, duplicate / instant-close / bulk-close flags, the in-scope population and the citywide type-year medians.
- **Marts** (`fct_cases`, `mart_*`): the analysis table and one table per dashboard CSV, each with an enforced contract.

Every mart reproduces the legacy `sql/build_db.sql` output exactly; `ingest/parity.py` checks this.
{% enddocs %}
