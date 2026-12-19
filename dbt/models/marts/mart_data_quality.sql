-- Data-quality counts reported on the methods page.
with cases as (
    select * from {{ ref('fct_cases') }}
),

c as (select count(*) as total from cases),

nonfo as (select * from cases where not is_info_request)

select sort, issue, cases, denominator, cases / denominator as pct from (
    select 1 as sort, 'Information requests (call-center Q&A, excluded)' as issue,
           count(*) filter (where is_info_request) as cases,
           (select total from c) as denominator from cases
    union all
    select 2, 'Service requests closed within 1 minute of opening (excluded)',
           count(*) filter (where closed_instantly), count(*) from nonfo
    union all
    select 3, 'Service requests with no close date (still open at snapshot)',
           count(*) filter (where is_open), count(*) from nonfo
    union all
    select 4, 'Service requests with no usable location',
           count(*) filter (where district is null), count(*) from nonfo
    union all
    select 5, 'Closed with note "Duplicate Request"',
           count(*) filter (where noted_duplicate), count(*) from nonfo
    union all
    select 6, 'Apparent duplicates (same type, same spot, within 7 days)',
           count(*) filter (where apparent_duplicate), count(*) from nonfo
    union all
    select 7, 'Closed as referred / service not needed / not found',
           count(*) filter (where status_notes in ('Referred to another organization',
               'Service Not Needed', 'Unable to find issue at location', 'Not Found',
               'Not Enough Information', 'The customer cancelled the request.')), count(*) from nonfo
    union all
    select 8, 'Closed in a bulk backlog purge (500+ same-type closes in a day, median age > 30 days)',
           count(*) filter (where bulk_closed), count(*) filter (where not is_open) from nonfo
    union all
    select 9, 'Service requests with no closing note at all',
           count(*) filter (where status_notes is null and not is_open), count(*) filter (where not is_open) from nonfo
)
order by sort
