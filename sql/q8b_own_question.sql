-- Q8b. Own question of member B (individual)
-- Question: For each station, what was the longest uninterrupted period it stayed completely empty (0 bikes), and which stations had the worst one?
-- Use: ROW_NUMBER twice (gaps and islands): the difference between the row number of the station and the row number inside "empty / not empty"
--      is constant while the station stays in the same state, so it identifies each empty spell. Then ROW_NUMBER keeps the longest spell of each
--      station and RANK orders the stations. A plain GROUP BY cannot do it, because it needs the order of the snapshots. Tables: station_status, stations.
-- Comment: 53 of the 79 stations were empty at least once. The duration goes from the first to the last empty snapshot of the spell, so it
--          only counts when the snapshots are continuous (one every 5 min). Several top spells cross the collector gaps (the host was suspended
--          from about 15:00 UTC on 2026-12-06 and overnight into 2026-12-07) and are inflated: Chuac (#1, 9h46 with only 4 snapshots instead of ~117),
--          Obelisco (#6, 5h43 with 2), Os Mallos-San Vicente (#7), Parque de Santa Margarita (#9), Rosales III and Os Mallos-Centro Cívico (#11).
--          We do not know if they stayed empty in between, so we discard them. The real longest spell is Agrela I: empty from 23:24 on 2026-12-05
--          to 09:02 on 2026-12-06 (9h38, 116 snapshots). It is followed by Agrela II (8h32), Marineda (7h54) and Sardiñeira-Intermodal (7h03).
--          All four happen overnight, not at rush hours: these stations empty in the evening and are not refilled until the next morning.
--          Spells during the day are much shorter (usually under 2 hours).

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
