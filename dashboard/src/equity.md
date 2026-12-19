---
title: Neighborhoods & equity
---

```js
import {C, SQL, pct, pct1, int, days, money} from "./components/style.js";
const districts = await FileAttachment("data/district_stats.csv").csv({typed: true});
const income = await FileAttachment("data/equity_income.csv").csv({typed: true});
const incomeByType = await FileAttachment("data/equity_income_by_type.csv").csv({typed: true});
const distType = await FileAttachment("data/district_type_median.csv").csv({typed: true});
const fastestRaw = d3.least(districts, (d) => d.median_days);
const slowestRaw = d3.greatest(districts, (d) => d.median_days);
const bestAdj = d3.greatest(districts, (d) => d.pct_beat_city_median);
const worstAdj = d3.least(districts, (d) => d.pct_beat_city_median);
const q1 = income[0], q5 = income[4];
const label = (s) => s.replace("Rubbish/Recyclable Material Collection", "Missed trash pickup").replace("Street Defect", "Street defect").replace("Maintenance Complaint", "Property maintenance").replace("Sanitation Violation", "Sanitation violation").replace("Illegal Dumping", "Illegal dumping").replace("Graffiti Removal", "Graffiti removal").replace("Abandoned Vehicle", "Abandoned vehicle").replace("Street Light Outage", "Street light outage");
const gap = (name) => {
  const rows = incomeByType.filter((d) => d.service_name === name);
  return {q1: rows.find((d) => d.income_quintile === 1), q5: rows.find((d) => d.income_quintile === 5)};
};
const rub = gap("Rubbish/Recyclable Material Collection");
const dump = gap("Illegal Dumping");
const light = gap("Street Light Outage");
```

# Does response time depend on where you live?

<p class="lede">Comparing raw response times across neighborhoods is misleading, because different parts of the city ask for different things. A district full of abandoned-vehicle reports will look slow even if every department treats it the same. This page compares like with like.</p>

## The raw comparison and why it misleads

```js
display(Plot.plot({
  width,
  height: 320,
  marginLeft: 90,
  marginRight: 60,
  x: {grid: true, label: "Median days to close, all service requests →"},
  y: {domain: d3.sort(districts, (d) => d.median_days).map((d) => d.district_label), label: null, tickSize: 0},
  marks: [
    Plot.barX(districts, {y: "district_label", x: "median_days", fill: C.gray, rx2: 4, insetTop: 2, insetBottom: 2}),
    Plot.text(districts, {y: "district_label", x: "median_days", text: (d) => days(d.median_days), textAnchor: "start", dx: 5, fill: "currentColor", fontSize: 11}),
    Plot.ruleX([0]),
    Plot.tip(districts, Plot.pointerY({y: "district_label", x: "median_days", title: (d) => `${d.district_label}\n${int(d.requests)} service requests\nMedian: ${days(d.median_days)}\nStill open: ${pct1(d.pct_open)}`}))
  ]
}))
```

<p class="takeaway"><b>Not a fair comparison:</b> ${fastestRaw.district_label}'s median is ${days(fastestRaw.median_days)} and ${slowestRaw.district_label}'s is ${days(slowestRaw.median_days)}. Most of that gap comes from <i>what</i> residents report, not how quickly it gets handled. Districts with many abandoned-vehicle and property-maintenance complaints, which take months anywhere in the city, look slow on this chart. <a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_district_stats.sql">SQL</a></p>

## Comparing like with like

For every request we ask: did it close faster than the **citywide median for the same request type in the same year**? If a district were treated exactly like the city as a whole, about **50%** of its requests would. Above 50% means faster than typical for that mix of requests; below means slower.

```js
const distSorted = d3.sort(districts, (d) => -d.pct_beat_city_median);
display(Plot.plot({
  width,
  height: 340,
  marginLeft: 90,
  x: {domain: [0.40, 0.60], grid: true, label: "Share closed faster than the citywide median for their type →", tickFormat: "%"},
  y: {domain: distSorted.map((d) => d.district_label), label: null, tickSize: 0},
  marks: [
    Plot.ruleX([0.5], {stroke: "currentColor", strokeOpacity: 0.6}),
    Plot.text([0.5], {x: (d) => d, frameAnchor: "top", text: () => "citywide typical", dy: -2, fontSize: 11, fill: "currentColor"}),
    Plot.ruleY(distSorted, {y: "district_label", x1: (d) => d.pct_beat_city_median - d.ci95, x2: (d) => d.pct_beat_city_median + d.ci95, stroke: C.blue, strokeWidth: 2}),
    Plot.dot(distSorted, {y: "district_label", x: "pct_beat_city_median", r: 5, fill: C.blue, stroke: "var(--theme-background)", strokeWidth: 1.5}),
    Plot.text(distSorted, {y: "district_label", x: (d) => d.pct_beat_city_median + d.ci95, text: (d) => pct1(d.pct_beat_city_median), dx: 6, textAnchor: "start", fontSize: 11, fill: "currentColor"}),
    Plot.tip(distSorted, Plot.pointerY({y: "district_label", x: "pct_beat_city_median", title: (d) => `${d.district_label}\n${pct1(d.pct_beat_city_median)} closed faster than typical for their type\n${int(d.requests)} requests`}))
  ]
}))
```

<p class="takeaway"><b>Takeaway:</b> Once request type is held constant, the spread narrows a lot, but it doesn't disappear. ${bestAdj.district_label} beats the citywide typical time on ${pct1(bestAdj.pct_beat_city_median)} of requests; ${worstAdj.district_label} on only ${pct1(worstAdj.pct_beat_city_median)}. These are 2024 council district boundaries, applied to all three years. Error bars are 95% intervals that assume independent requests, so they understate the real uncertainty. <a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_district_stats.sql">SQL</a></p>

<details>
<summary>Median days by district for the 8 most common request types</summary>

```js
display(Plot.plot({
  width,
  height: 8 * 34 + 60,
  marginLeft: 200,
  padding: 0.06,
  x: {domain: d3.range(1, 11).map((d) => `District ${d}`), label: null, axis: "top", tickSize: 0, tickFormat: (d) => d.replace("District ", "D")},
  y: {label: null, tickSize: 0, tickFormat: label},
  color: {type: "log", scheme: "blues", legend: true, label: "Median days to close"},
  marks: [
    Plot.cell(distType, {x: "district_label", y: "service_name", fill: (d) => d.median_days ?? 400, inset: 0.5, rx: 3}),
    Plot.text(distType, {x: "district_label", y: "service_name", text: (d) => d.median_days == null ? ">350" : d.median_days < 10 ? d.median_days.toFixed(1) : Math.round(d.median_days), fill: (d) => (d.median_days ?? 400) > 60 ? "white" : "black", fontSize: 10}),
    Plot.tip(distType, Plot.pointer({x: "district_label", y: "service_name", title: (d) => `${d.service_name}, ${d.district_label}\n${int(d.requests)} requests\nMedian: ${days(d.median_days)}`}))
  ]
}))
```

<a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_district_type_median.sql">SQL</a>
</details>

<br>

## Income

Each request is matched to its census tract. Tracts are grouped into five equal-sized bands (quintiles) by median household income, from the ACS 2020–2024 5-year estimates.

```js
display(Plot.plot({
  width,
  height: 280,
  marginLeft: 170,
  x: {domain: [0.40, 0.60], grid: true, label: "Share closed faster than the citywide median for their type →", tickFormat: "%"},
  y: {domain: income.map((d) => d.quintile_label), label: null, tickSize: 0, tickFormat: (d) => {const r = income.find((x) => x.quintile_label === d); return `${d} (${money(r.income_min / 1000)}k–${money(r.income_max / 1000)}k)`;}},
  marks: [
    Plot.ruleX([0.5], {stroke: "currentColor", strokeOpacity: 0.6}),
    Plot.ruleY(income, {y: "quintile_label", x1: (d) => d.pct_beat_city_median - d.ci95, x2: (d) => d.pct_beat_city_median + d.ci95, stroke: C.blue, strokeWidth: 2}),
    Plot.dot(income, {y: "quintile_label", x: "pct_beat_city_median", r: 5, fill: C.blue, stroke: "var(--theme-background)", strokeWidth: 1.5}),
    Plot.text(income, {y: "quintile_label", x: (d) => d.pct_beat_city_median + d.ci95, text: (d) => pct1(d.pct_beat_city_median), dx: 6, textAnchor: "start", fontSize: 11, fill: "currentColor"}),
    Plot.tip(income, Plot.pointerY({y: "quintile_label", x: "pct_beat_city_median", title: (d) => `${d.quintile_label}: ${money(d.income_min)}–${money(d.income_max)}\n${d.tracts} tracts, ${int(d.requests)} requests\nFaster than typical: ${pct1(d.pct_beat_city_median)}\nRaw median: ${days(d.median_days)}\nStill open: ${pct1(d.pct_open)}`}))
  ]
}))
```

<p class="takeaway"><b>Takeaway:</b> Requests from the lowest-income fifth of tracts beat the typical time ${pct1(q1.pct_beat_city_median)} of the time, compared with ${pct1(q5.pct_beat_city_median)} in the highest-income fifth. The gap is steady across the bands but modest: about ${Math.round((q5.pct_beat_city_median - q1.pct_beat_city_median) * 100)} percentage points. The raw medians (${days(q1.median_days)} vs. ${days(q5.median_days)}) look far worse, but that is mostly request mix again. <a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_equity_income.sql">SQL</a></p>

### The gap isn't uniform. It comes from a few services.

<p class="muted">Each panel is one of the 8 most common request types. A line sloping upward means requests in higher-income tracts close faster than typical more often.</p>

```js
const typeOrder = d3.groupSort(incomeByType, (v) => -(v.find((d) => d.income_quintile === 5).pct_beat_city_median - v.find((d) => d.income_quintile === 1).pct_beat_city_median), (d) => d.service_name);
const nCols = width < 640 ? 2 : 4;
const ibt = incomeByType.map((d) => {const i = typeOrder.indexOf(d.service_name); return {...d, col: i % nCols, row: Math.floor(i / nCols)};});
display(Plot.plot({
  width,
  height: (8 / nCols) * 200 + 40,
  marginLeft: 50,
  fx: {axis: null, padding: 0.1},
  fy: {axis: null, padding: 0.18},
  x: {domain: [1, 2, 3, 4, 5], label: "Income quintile (1 = lowest) →", ticks: [1, 2, 3, 4, 5]},
  y: {domain: [0.25, 0.72], grid: true, tickFormat: "%", label: "↑ Faster than typical"},
  marks: [
    Plot.ruleY([0.5], {stroke: "currentColor", strokeOpacity: 0.5}),
    Plot.line(ibt, {fx: "col", fy: "row", x: "income_quintile", y: "pct_beat_city_median", stroke: C.blue, strokeWidth: 2}),
    Plot.dot(ibt, {fx: "col", fy: "row", x: "income_quintile", y: "pct_beat_city_median", fill: C.blue, r: 3.5, stroke: "var(--theme-background)"}),
    Plot.text(ibt.filter((d) => d.income_quintile === 1), {fx: "col", fy: "row", text: (d) => label(d.service_name), frameAnchor: "top-left", dx: 6, dy: 6, fontSize: 11, fontWeight: 600, fill: "currentColor"}),
    Plot.tip(ibt, Plot.pointer({fx: "col", fy: "row", x: "income_quintile", y: "pct_beat_city_median", title: (d) => `${d.service_name}\n${d.quintile_label}: ${pct1(d.pct_beat_city_median)} faster than typical\nMedian ${days(d.median_days)} · ${int(d.requests)} requests`}))
  ]
}))
```

<p class="takeaway"><b>Takeaway:</b> Missed trash and recycling pickups show the steepest gradient. In the lowest-income tracts ${pct(rub.q1.pct_beat_city_median)} close faster than typical, against ${pct(rub.q5.pct_beat_city_median)} in the highest-income tracts (medians ${days(rub.q1.median_days)} vs. ${days(rub.q5.median_days)}). Illegal dumping follows the same pattern (${pct(dump.q1.pct_beat_city_median)} vs. ${pct(dump.q5.pct_beat_city_median)}). Some services run the other way: street-light outages close <i>faster</i> in lower-income tracts (${pct(light.q1.pct_beat_city_median)} vs. ${pct(light.q5.pct_beat_city_median)}). <a href="https://github.com/c-tonneslan/philly-311/blob/main/dbt/models/marts/mart_equity_income_by_type.sql">SQL</a></p>

<div class="note" label="What this does and doesn't show">
These are <b>associations, not proof of unequal treatment.</b> Request type is held constant, but plenty else isn't. Within one type the work can differ (a single missed bag vs. a whole block of missed pickups), as can the sanitation district and crew, the share of duplicate reports, and how departments close tickets. Income bands are tract-level estimates with their own margins of error. The pattern is consistent enough to warrant a closer look by the departments involved. It isn't enough to say why it exists.
</div>

<style>
.lede { font-size: 1.1rem; max-width: 720px; }
.takeaway { max-width: 760px; border-left: 3px solid var(--theme-foreground-focus); padding-left: 0.8rem; }
</style>
