// Shared formatting + palette (reference palette, light-mode steps; mid-tones
// that also hold up on the dark theme).
import * as d3 from "npm:d3";

export const C = {
  blue: "#257de0",
  orange: "#f47230",
  gray: "#9c9c9c",
  grid: "currentColor"
};

export const SQL = (name) =>
  `https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_${name}.sql`;

export const pct = d3.format(".0%");
export const pct1 = d3.format(".1%");
export const int = d3.format(",d");
export const days = (d) =>
  d == null || Number.isNaN(d) ? "> 350 days" : d < 10 ? `${d.toFixed(1)} days` : `${Math.round(d)} days`;
export const money = d3.format("$,.0f");
