-- Data-quality counts reported on the methods page.
WITH c AS (SELECT count(*) AS total FROM cases),
nonfo AS (SELECT * FROM cases WHERE NOT is_info_request)
SELECT sort, issue, cases, denominator, cases / denominator AS pct FROM (
    SELECT 1 AS sort, 'Information requests (call-center Q&A, excluded)' AS issue,
           count(*) FILTER (WHERE is_info_request) AS cases,
           (SELECT total FROM c) AS denominator FROM cases
    UNION ALL
    SELECT 2, 'Service requests closed within 1 minute of opening (excluded)',
           count(*) FILTER (WHERE closed_instantly), count(*) FROM nonfo
    UNION ALL
    SELECT 3, 'Service requests with no close date (still open at snapshot)',
           count(*) FILTER (WHERE is_open), count(*) FROM nonfo
    UNION ALL
    SELECT 4, 'Service requests with no usable location',
           count(*) FILTER (WHERE district IS NULL), count(*) FROM nonfo
    UNION ALL
    SELECT 5, 'Closed with note "Duplicate Request"',
           count(*) FILTER (WHERE noted_duplicate), count(*) FROM nonfo
    UNION ALL
    SELECT 6, 'Apparent duplicates (same type, same spot, within 7 days)',
           count(*) FILTER (WHERE apparent_duplicate), count(*) FROM nonfo
    UNION ALL
    SELECT 7, 'Closed as referred / service not needed / not found',
           count(*) FILTER (WHERE status_notes IN ('Referred to another organization',
               'Service Not Needed', 'Unable to find issue at location', 'Not Found',
               'Not Enough Information', 'The customer cancelled the request.')), count(*) FROM nonfo
    UNION ALL
    SELECT 8, 'Closed in a bulk backlog purge (500+ same-type closes in a day, median age > 30 days)',
           count(*) FILTER (WHERE bulk_closed), count(*) FILTER (WHERE NOT is_open) FROM nonfo
    UNION ALL
    SELECT 9, 'Service requests with no closing note at all',
           count(*) FILTER (WHERE status_notes IS NULL AND NOT is_open), count(*) FILTER (WHERE NOT is_open) FROM nonfo
)
ORDER BY sort
