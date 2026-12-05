-- Q4. Daily profile
-- Question: The average percentage of bikes available for each hour of the day, on weekdays and at weekends, in two columns.
-- Use: EXTRACT(hour ...), EXTRACT(isodow ...). Tables: sample_status, sample_stations.
-- Comment: On weekdays, average bike availability drops sharply during the morning commute from 50.17% at 06:00 to a trough of 36.39% at 09:00 before gradually recovering through midday. 
-- On weekends, availability bottoms out earlier around 06:00 (38.21%) due to late-night leisure usage and climbs steadily throughout the morning and midday to reach 57.38% by 14:00.

SELECT
    EXTRACT(hour FROM s.last_reported)::int AS hour_of_day,
    ROUND(
        AVG(100.0 * s.num_bikes_available / NULLIF(st.capacity, 0))
        FILTER (WHERE EXTRACT(isodow FROM s.last_reported) BETWEEN 1 AND 5),
        2
    ) AS weekday_pct,
    ROUND(
        AVG(100.0 * s.num_bikes_available / NULLIF(st.capacity, 0))
        FILTER (WHERE EXTRACT(isodow FROM s.last_reported) IN (6, 7)),
        2
    ) AS weekend_pct
FROM sample_status s
JOIN sample_stations st USING (station_id)
GROUP BY hour_of_day
ORDER BY hour_of_day;