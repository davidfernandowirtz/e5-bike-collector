-- Q8a. Own question of member A (individual)
-- Question: Top 5 stations with the highest total bicycle turnover.
-- Window function: LAG() OVER (PARTITION BY s.station_id ORDER BY s.last_reported) and RANK() OVER (ORDER BY total_turnover DESC)
-- Comment: Central and coastal hubs lead total bike turnover across 300 valid 5-minute intervals: Puerta Real ranks first (377 movements: 194 taken, 183 returned), followed by Plaza De Pontevedra (292) and Obelisco (284). 
-- Torre de Hércules and Plaza de Tabacos tie for 4th place at 254 movements each (separated by the deterministic station_id tie-breaker), showing balanced bidirectional flow across the main urban hubs.

WITH step_changes AS (
    SELECT
        s.station_id,
        st.name,
        s.num_bikes_available - LAG(s.num_bikes_available) OVER w AS delta_bikes,
        EXTRACT(EPOCH FROM (s.last_reported - LAG(s.last_reported) OVER w)) / 60.0 AS interval_min
    FROM station_status s
    JOIN stations st ON s.station_id = st.station_id
    WINDOW w AS (PARTITION BY s.station_id ORDER BY s.last_reported)
),
station_turnover AS (
    SELECT
        station_id,
        name,
        COUNT(*) AS valid_intervals,
        SUM(ABS(delta_bikes)) AS total_turnover,
        SUM(CASE WHEN delta_bikes < 0 THEN ABS(delta_bikes) ELSE 0 END) AS bikes_taken,
        SUM(CASE WHEN delta_bikes > 0 THEN delta_bikes ELSE 0 END) AS bikes_returned
    FROM step_changes
    WHERE interval_min <= 6
    GROUP BY station_id, name
)
SELECT
    RANK() OVER (ORDER BY total_turnover DESC, station_id ASC) AS rank,
    station_id,
    name,
    valid_intervals,
    bikes_taken,
    bikes_returned,
    total_turnover
FROM station_turnover
ORDER BY total_turnover DESC, station_id ASC
LIMIT 5;