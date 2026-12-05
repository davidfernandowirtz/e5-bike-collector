-- Q3. Biggest drop
-- Question: The five largest decreases in the number of bikes between two consecutive snapshots of the same station.
-- Use: LAG. Only compare snapshots that are five minutes apart. Table: sample_status.
-- Comment: The largest five-minute drops are 4 bikes (at stations 14 and 10) followed by 3 bikes (at stations 10 and 1), 
-- occurring mostly during morning (08:00) and afternoon/evening (17:15–18:00) commuting peaks. Filtering strictly for 5-minute intervals ensures these values reflect real short-term demand spikes rather than cumulative changes across data collection gaps.

WITH largests as(
SELECT station_id, last_reported,
LAG(last_reported) OVER w AS prev_reported,
LAG(num_bikes_available) OVER w  - num_bikes_available  as num_bikes
FROM sample_status
WINDOW w AS (PARTITION BY station_id
))

SELECT
    station_id,
    prev_reported,
    last_reported,
    num_bikes
FROM largests
WHERE last_reported - prev_reported = INTERVAL '5 minutes'
  AND num_bikes > 0
ORDER BY num_bikes DESC
LIMIT 5;