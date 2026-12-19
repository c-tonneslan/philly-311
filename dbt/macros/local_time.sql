{#
  CARTO serves timestamps in UTC. Calendar buckets (month opened, year, close
  date) should follow Philadelphia's wall clock, so convert explicitly instead
  of relying on the session time zone. Returns a naive TIMESTAMP in local time.
  Durations are still computed on the UTC instants, so DST changes never add
  or remove an hour from a time-to-close.
#}
{% macro to_local(ts) -%}
    timezone('{{ var("local_tz") }}', {{ ts }})
{%- endmacro %}
