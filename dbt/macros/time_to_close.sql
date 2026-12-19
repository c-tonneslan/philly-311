{#
  Open cases are treated as "not closed yet": they get an infinite duration so
  they sort last in every percentile.
#}
{% macro dur_or_inf(days) -%}
    coalesce({{ days }}, 'infinity'::DOUBLE)
{%- endmacro %}

{#
  Every case has at least `min_followup_days` (about 350) days of follow-up, so
  a percentile below that is exact. One above it could still move as old open
  cases close, so it is reported as NULL ("> 350 days" on the dashboard).
#}
{% macro not_reached(x) -%}
    case when {{ x }} > (select min_followup_days from {{ ref('int_snapshot_meta') }})
         then null else {{ x }} end
{%- endmacro %}
