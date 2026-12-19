// Observable Framework config: https://observablehq.com/framework/config
export default {
  title: "Philly 311: How fast does the city respond?",
  root: "src",
  pages: [
    {name: "Overview", path: "/"},
    {name: "Neighborhoods & equity", path: "/equity"},
    {name: "Methods & caveats", path: "/methods"}
  ],
  theme: ["air", "near-midnight"],
  head: `<link rel="icon" href="data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><text y='.9em' font-size='90'>📞</text></svg>">`,
  footer: `Data: City of Philadelphia 311 (OpenDataPhilly, CARTO API), U.S. Census ACS 5-year. Analysis by <a href="https://github.com/c-tonneslan">Charles Tonneslan</a> · <a href="https://github.com/c-tonneslan/philly-311">Source on GitHub</a>`,
  sidebar: true,
  toc: true,
  pager: false,
  search: false
};
