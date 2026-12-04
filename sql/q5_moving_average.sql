-- Q5. Moving average
-- Question: For station 1, the average number of bikes in the last hour at each moment, by rows (ROWS) and by time (RANGE), around 9 April at 14:00.
-- Use: AVG ... OVER with ROWS and with RANGE. Explain the difference in the comment. Table: sample_status.
-- Comment: Both windows cover the last hour (13 snapshots, 5 minutes apart) until the collector stops between 12:55 and 15:00. After the gap, ROWS still averages the last 13 rows, so at 15:00 it mixes in data from before 13:00 (9.62 bikes), while RANGE only uses what was really reported in the last hour (1 row at 15:00, 11 bikes) and recovers 13 rows as new data arrives. ROWS counts rows; RANGE counts time, so RANGE is the right one when there are gaps.

WITH windows AS (
    SELECT last_reported,
           num_bikes_available,
           ROUND(AVG(num_bikes_available) OVER (
               ORDER BY last_reported
               ROWS BETWEEN 12 PRECEDING AND CURRENT ROW), 2)                   AS avg_rows,
           COUNT(*) OVER (
               ORDER BY last_reported
               ROWS BETWEEN 12 PRECEDING AND CURRENT ROW)                       AS n_rows,
           ROUND(AVG(num_bikes_available) OVER (
               ORDER BY last_reported
               RANGE BETWEEN INTERVAL '1 hour' PRECEDING AND CURRENT ROW), 2)   AS avg_range,
           COUNT(*) OVER (
               ORDER BY last_reported
               RANGE BETWEEN INTERVAL '1 hour' PRECEDING AND CURRENT ROW)       AS n_range
    FROM sample_status
    WHERE station_id = '1'
)
SELECT *
FROM windows
WHERE last_reported BETWEEN TIMESTAMPTZ '2026-04-09 12:30+00' AND TIMESTAMPTZ '2026-04-09 15:30+00'
ORDER BY last_reported;
