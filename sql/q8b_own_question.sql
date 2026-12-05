-- Q8b. Own question of member B (individual)
-- Question: For each station, what was the longest uninterrupted period it stayed completely empty (0 bikes), and which stations had the worst one?
-- Use: ROW_NUMBER twice (gaps and islands): the difference between the row number of the station and the row number inside "empty / not empty"
--      is constant while the station stays in the same state, so it identifies each empty spell. Then ROW_NUMBER keeps the longest spell of each
--      station and RANK orders the stations. A plain GROUP BY cannot do it, because it needs the order of the snapshots. Tables: station_status, stations.
-- Comment: (run it on your data and replace this text with your interpretation: which station had the longest empty spell, when (time of day / day),
--          how long it lasted, and whether it matches the rush hours. Note: the duration goes from the first to the last empty snapshot of the spell.)

WITH numbered AS (
    SELECT station_id,
           last_reported,
           num_bikes_available = 0 AS is_empty,
           ROW_NUMBER() OVER (PARTITION BY station_id ORDER BY last_reported)
         - ROW_NUMBER() OVER (PARTITION BY station_id, num_bikes_available = 0 ORDER BY last_reported) AS spell
    FROM station_status
),
empty_spells AS (
    SELECT station_id,
           MIN(last_reported)                      AS empty_from,
           MAX(last_reported)                      AS empty_until,
           MAX(last_reported) - MIN(last_reported) AS duration,
           COUNT(*)                                AS snapshots
    FROM numbered
    WHERE is_empty
    GROUP BY station_id, spell
),
longest AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY station_id ORDER BY duration DESC, empty_from) AS rn
    FROM empty_spells
)
SELECT RANK() OVER (ORDER BY l.duration DESC) AS rank,
       l.station_id,
       s.name,
       l.empty_from,
       l.empty_until,
       l.duration,
       l.snapshots
FROM longest l
JOIN stations s ON s.station_id = l.station_id
WHERE l.rn = 1
ORDER BY rank, l.station_id;
