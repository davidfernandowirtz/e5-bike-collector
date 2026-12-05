-- Q2. Often empty
-- Question: The five stations with the highest percentage of snapshots with no bikes.
-- Use: RANK. Explain in the comment what happens with ties. Tables: sample_status, sample_stations.
-- Comment: (replace this text with your interpretation of the result, in one or two sentences)

WITH statss AS (
    SELECT
        s.station_id,
        st.name,
        COUNT(*) FILTER (WHERE num_bikes_available = 0) * 100.0 / COUNT(*) as percentages
    FROM sample_status s
    JOIN sample_stations st USING (station_id)
    GROUP BY s.station_id , st.name
), ranks AS (
    SELECT 
    *, 
    RANK() OVER (ORDER BY percentages DESC) as rnk
    FROM statss
)

SELECT  *
FROM ranks
WHERE rnk <= 5
ORDER BY rnk ASC