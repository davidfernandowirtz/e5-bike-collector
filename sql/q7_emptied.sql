-- Q7. Emptied
-- Question: How many times each station became empty (bikes in the previous snapshot, none in the current one), ranked.
-- Use: LAG and a ranking function. Table: sample_status.
-- Comment: Agra do Orzán became empty most often (72 times in the week, about 10 a day), followed by Riazor (66) and Elviña (64); Santa Margarida (30) and Mesoiro (31) the least. RANK gives the same position to ties (A Falperra, Zalaeta and Palexco share 8th) and then skips numbers (the next one is 11th).

WITH changes AS (
    SELECT station_id,
           num_bikes_available,
           LAG(num_bikes_available) OVER (PARTITION BY station_id ORDER BY last_reported) AS prev_bikes
    FROM sample_status
),
emptied AS (
    SELECT station_id,
           COUNT(*) FILTER (WHERE prev_bikes > 0 AND num_bikes_available = 0) AS times_emptied
    FROM changes
    GROUP BY station_id
)
SELECT RANK() OVER (ORDER BY e.times_emptied DESC) AS rank,
       e.station_id,
       s.name,
       e.times_emptied
FROM emptied e
JOIN sample_stations s ON s.station_id = e.station_id
ORDER BY rank, e.station_id;
