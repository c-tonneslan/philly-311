---
title: Overview
toc: false
---

```js
import {C, SQL, pct, pct1, int, days} from "./components/style.js";
const kpis = (await FileAttachment("data/kpis.csv").csv({typed: true}))[0];
const types = await FileAttachment("data/type_stats.csv").csv({typed: true});
const monthly = await FileAttachment("data/monthly.csv").csv({typed: true});
const seasonality = await FileAttachment("data/seasonality.csv").csv({typed: true});
const byName = new Map(types.map((d) => [d.service_name, d]));
const av = byName.get("Abandoned Vehicle");
const rubbish = byName.get("Rubbish/Recyclable Material Collection");
const pothole = byName.get("Street Defect");
const maint = byName.get("Maintenance Complaint");
const jul25 = monthly.find((d) => d.month.getUTCFullYear() === 2025 && d.month.getUTCMonth() === 6);
const typicalRubbish = d3.median(monthly.filter((d) => d !== jul25), (d) => d.rubbish_requests);
```

# How fast does Philadelphia close 311 requests?

<p class="lede">Three years of Philadelphia 311 service requests (${kpis.first_request_date.toISOString().slice(0, 4)}–${kpis.last_request_date.toISOString().slice(0, 4)}), analyzed in SQL. How long do requests take to close, which ones wait longest, and does it depend on where you live?</p>

<div class="grid grid-cols-4">
  <div class="card">
    <h2>Service requests</h2>
    <span class="big">${int(kpis.service_requests)}</span>
    <p class="muted">excludes ${int(kpis.info_requests)} information-only calls</p>
  </div>
  <div class="card">
    <h2>Median time to close</h2>
    <span class="big">${days(kpis.median_days)}</span>
    <p class="muted">half of requests close faster than this</p>
  </div>
  <div class="card">
    <h2>Slowest 10% take</h2>
    <span class="big">${kpis.p90_days == null ? "> 1 year" : days(kpis.p90_days)}</span>
    <p class="muted">or are still open</p>
  </div>
  <div class="card">
    <h2>Still open</h2>
    <span class="big">${pct1(kpis.pct_open)}</span>
    <p class="muted">${int(kpis.open_service_requests)} requests, as of ${kpis.snapshot_date.toISOString().slice(0, 10)}</p>
  </div>
</div>

## Key findings

1. **"How long" depends almost entirely on what you ask for.** A homeless-outreach request typically closes in about a day and a missed trash pickup in ${days(rubbish.median_days)}, but a pothole or other street defect takes ${days(pothole.median_days)}, an L&I property maintenance complaint ${days(maint.median_days)}, and an abandoned vehicle ${days(av.median_days)}.
2. **Abandoned vehicles are the city's biggest backlog.** They are the #${av.volume_rank} most common request (${int(av.requests)} in three years), only ${pct(av.pct_within_30d)} close within a month, and ${pct(av.pct_bulk_closed)} were closed in mass cleanups in late October 2025 rather than one at a time. Their "time to close" partly measures when the backlog was cleared.
3. **Demand is seasonal.** Pothole reports peak in March–April as freeze-thaw damage shows up; trash, dumping and housing complaints peak in July–August; almost everything drops in December.
4. **The July 2025 municipal workers' strike shows up clearly:** ${int(jul25.rubbish_requests)} missed-trash requests that month, about ${(jul25.rubbish_requests / typicalRubbish).toFixed(1)}× a typical month.
5. **Lower-income areas wait somewhat longer, even comparing the same request type.** The gap is modest overall but large for trash collection and illegal dumping. See [Neighborhoods & equity](./equity).

## Which requests close fastest, and slowest?

<p class="muted">Each row is a request type with at least 1,500 requests in 2023–2025. The dot is the median (half close faster); the line runs to the 90th percentile. An arrow means more than 10% of that type took over 350 days or are still open. Log scale.</p>

```js
const typeRows = types
  .map((d) => ({...d, label: d.service_name.replace("Rubbish/Recyclable Material Collection", "Missed trash/recycling pickup").replace("Street Defect", "Street defect (potholes etc.)"), p90_plot: d.p90_days ?? 900, open_tail: d.p90_days == null}))
  .sort((a, b) => (a.median_days ?? 1e9) - (b.median_days ?? 1e9));
```

```js
display(Plot.plot({
  width,
  height: typeRows.length * 22 + 70,
  marginLeft: width < 640 ? 150 : 250,
  marginBottom: 50,
  marginRight: 30,
  x: {type: "log", domain: [0.5, 1000], label: "Days from request to close →", grid: true, ticks: [1, 2, 7, 14, 30, 90, 180, 365]},
  y: {domain: typeRows.map((d) => d.label), label: null, tickSize: 0, tickFormat: (d) => width < 640 && d.length > 24 ? d.slice(0, 23) + "…" : d},
  marks: [
    Plot.axisX({ticks: [1, 2, 7, 14, 30, 90, 180, 365], tickFormat: () => "", label: "Days from request to close (log scale) →", labelOffset: 40}),
    Plot.text((width < 640 ? [[1, "1d"], [7, "1wk"], [30, "1mo"], [365, "1yr"]] : [[1, "1 day"], [2, "2 days"], [7, "1 week"], [14, "2 weeks"], [30, "1 month"], [90, "3 months"], [180, "6 months"], [365, "1 year"]]), {x: "0", text: "1", frameAnchor: "bottom", dy: 18, fontSize: 10, fill: "currentColor"}),
    Plot.ruleY(typeRows.filter((d) => !d.open_tail), {y: "label", x1: "median_days", x2: "p90_days", stroke: C.blue, strokeOpacity: 0.45, strokeWidth: 2}),
    Plot.link(typeRows.filter((d) => d.open_tail && d.median_days != null), {y1: "label", y2: "label", x1: "median_days", x2: 1000, stroke: C.blue, strokeOpacity: 0.45, strokeWidth: 2, markerEnd: "arrow"}),
    Plot.dot(typeRows.filter((d) => d.median_days != null), {y: "label", x: "median_days", r: 4.5, fill: C.blue, stroke: "var(--theme-background)", strokeWidth: 1.5}),
    Plot.text(typeRows.filter((d) => d.median_days == null), {y: "label", x: 1000, text: (d) => `median > 350 days (${pct(d.pct_open)} still open)`, textAnchor: "end", fill: "currentColor", fontSize: 11}),
    Plot.tip(typeRows, Plot.pointerY({y: "label", x: (d) => d.median_days ?? 350, title: (d) => `${d.service_name}\n${d.agency}\n${int(d.requests)} requests\nMedian: ${days(d.median_days)}\n90th pct: ${days(d.p90_days)}\nClosed within 7 days: ${pct(d.pct_within_7d)}\nStill open: ${pct1(d.pct_open)}`}))
  ]
}))
```

<p class="takeaway"><b>Takeaway:</b> Quick, operational jobs (salting, inlet cleaning, traffic signals, outreach) usually close within a few days. Jobs that need an inspection, a legal process, or a capital fix (property maintenance, license and fire-safety complaints, abandoned vehicles, traffic calming) take months. Comparing areas without accounting for this mix would be misleading. <a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_type_stats.sql">SQL</a></p>

## When do requests come in?

```js
const strikeMonth = monthly.filter((d) => d === jul25);
const series = monthly.flatMap((d) => [
  {month: d.month, series: "All service requests", value: d.requests},
  {month: d.month, series: "Missed trash/recycling", value: d.rubbish_requests}
]);
display(Plot.plot({
  width,
  height: 300,
  marginRight: width < 640 ? 20 : 150,
  y: {grid: true, label: "Requests per month", tickFormat: "s"},
  x: {label: null},
  color: {domain: ["All service requests", "Missed trash/recycling"], range: [C.blue, C.orange], legend: true},
  marks: [
    Plot.ruleY([0]),
    Plot.line(series, {x: "month", y: "value", stroke: "series", strokeWidth: 2, curve: "monotone-x"}),
    Plot.text(width < 640 ? [] : series.filter((d) => +d.month === +monthly.at(-1).month), {x: "month", y: "value", text: "series", fill: "currentColor", textAnchor: "start", dx: 8, fontSize: 11}),
    Plot.dot(strikeMonth, {x: "month", y: "rubbish_requests", r: 5, fill: C.orange, stroke: "var(--theme-background)", strokeWidth: 2}),
    Plot.text(strikeMonth, {x: "month", y: "rubbish_requests", text: () => "July 2025 strike", dy: -12, fill: "currentColor", fontSize: 11}),
    Plot.tip(series, Plot.pointerX({x: "month", y: "value", stroke: "series", title: (d) => `${d.month.toLocaleString("en-US", {month: "long", year: "numeric", timeZone: "UTC"})}\n${d.series}: ${int(d.value)}`}))
  ]
}))
```

<p class="takeaway"><b>Takeaway:</b> The city gets roughly ${int(d3.mean(monthly, (d) => d.requests) / 1000) }k service requests a month, with summer peaks and December lows. The spike in July 2025 lines up with the DC 33 strike (July 1–9), when trash collection stopped. <a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_monthly.sql">SQL</a></p>

### Seasonality by request type

<p class="muted">100 = the type's average month. Red months are busier than usual, blue months quieter.</p>

```js
const seasonTypes = d3.groupSort(seasonality, (v) => -d3.max(v, (d) => d.seasonal_index) + d3.min(v, (d) => d.seasonal_index), (d) => d.service_name);
display(Plot.plot({
  width,
  height: 12 * 26 + 60,
  marginLeft: width < 640 ? 150 : 250,
  padding: 0.06,
  x: {domain: seasonality.slice(0, 12).map((d) => d.month_name), label: null, axis: "top", tickSize: 0, tickFormat: (d) => width < 640 ? d[0] : d},
  y: {domain: seasonTypes, label: null, tickSize: 0, tickFormat: (d) => {const t = d.replace("Rubbish/Recyclable Material Collection", "Missed trash/recycling pickup"); return width < 640 && t.length > 24 ? t.slice(0, 23) + "…" : t;}},
  color: {type: "diverging-log", pivot: 100, domain: [40, 250], range: ["#1b64be", "#efefef", "#d33a3b"], interpolate: "lab", legend: true, label: "Seasonal index (100 = average month)", ticks: [50, 75, 100, 150, 200]},
  marks: [
    Plot.cell(seasonality, {x: "month_name", y: "service_name", fill: "seasonal_index", inset: 0.5, rx: 3}),
    Plot.tip(seasonality, Plot.pointer({x: "month_name", y: "service_name", title: (d) => `${d.service_name}, ${d.month_name}\n${int(d.avg_requests)} requests in an average ${d.month_name}\nIndex: ${d.seasonal_index}`}))
  ]
}))
```

<p class="takeaway"><b>Takeaway:</b> Street defects (mostly potholes) run about 50% above average in March and April. Trash, dumping, and property-maintenance complaints peak in July and August. Staffing that follows these cycles would match demand better than a flat schedule. <a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_seasonality.sql">SQL</a></p>

<style>
.lede { font-size: 1.15rem; max-width: 720px; }
.takeaway { max-width: 760px; border-left: 3px solid var(--theme-foreground-focus); padding-left: 0.8rem; }
.card h2 { font-size: 0.85rem; }
.card p.muted { margin: 0.2rem 0 0; font-size: 0.8rem; color: var(--theme-foreground-muted); }
</style>
