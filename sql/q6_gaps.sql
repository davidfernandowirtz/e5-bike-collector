-- Q6. Gaps
-- Question: The periods when the collector stored nothing for more than ten minutes, with start, end and duration.
-- Use: LAG. Table: sample_status.
-- Comment: There is one gap in the whole week: nothing was stored from 9 April 12:55 to 15:00 (2 h 05 min, 24 missing rounds of 5 minutes). It explains why the sample has 1,992 collection moments instead of the 2,016 of a full week.

WITH moments AS (
    SELECT DISTINCT last_reported
    FROM sample_status
),
steps AS (
    SELECT LAG(last_reported) OVER (ORDER BY last_reported) AS gap_start,
           last_reported                                    AS gap_end
    FROM moments
)
SELECT gap_start,
       gap_end,
       gap_end - gap_start AS duration
FROM steps
WHERE gap_end - gap_start > INTERVAL '10 minutes'
ORDER BY gap_start;
