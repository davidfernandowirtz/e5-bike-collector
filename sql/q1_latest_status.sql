-- Q1. Latest status
-- Question: For each station, its latest snapshot with the name and the percentage of the station that is full.
-- Use: ROW_NUMBER. Tables: sample_status, sample_stations.
-- Comment: All stations share the same latest timestamp (2026-04-12 23:55 UTC), showing a stark late-night imbalance across the network. Central and coastal stations like Obelisco, Ciudad Vieja, and Oza are 100% full, 
-- whereas peripheral/uphill stations such as A Falperra, Castrillón, and Eirís are completely empty (0%).
WITH latest AS (
    SELECT
        s.station_id,
        st.name,
        s.last_reported,
        s.num_bikes_available,
        st.capacity,
        ROUND(100.0 * s.num_bikes_available / st.capacity, 1) AS pct_full,
        ROW_NUMBER() OVER (PARTITION BY s.station_id ORDER BY s.last_reported DESC) AS rn
    FROM sample_status s
    JOIN sample_stations st USING (station_id)
)
SELECT station_id, name, last_reported, num_bikes_available, capacity, pct_full
FROM latest
WHERE rn = 1
ORDER BY station_id;