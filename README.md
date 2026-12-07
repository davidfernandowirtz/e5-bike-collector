# E5 · Bike collector

Members: **A** = (name, GitHub user) · **B** = (name, GitHub user)

Project board: (link) · Merged pull requests: (link to the Pull requests tab with the filter `is:pr is:merged`)

## 1. How to run

(Steps to start PostgreSQL and the collector with Docker, and to run the notebooks. Someone who has never seen the project must be able to follow them.)

## 2. The feed

Source: [`notebooks/E5_explore_feed.ipynb`](notebooks/E5_explore_feed.ipynb). The feed is read from the index `gbfs.json` (auto-discovery); the URLs are never hard-coded.

| Field | File | Meaning | Stored in |
|---|---|---|---|
| `station_id` | both | Unique station identifier (a hash string); the key that joins both files | `stations` (PK) and `station_status` (part of PK) |
| `name` | station_information | Station name | `stations` |
| `lat`, `lon` | station_information | Station coordinates (WGS84) | `stations` |
| `capacity` | station_information | Number of docks in the station | `stations` |
| `address`, `post_code`, `rental_methods`, `rental_uris` | station_information | Street address, postcode, payment methods, rental links | Not stored |
| `last_reported` | station_status | Unix time (seconds, UTC) of the station's last report; stored as `timestamptz` | `station_status` (part of PK) |
| `num_bikes_available` | station_status | Bikes that can be rented now | `station_status` |
| `num_docks_available` | station_status | Free docks where a bike can be returned | `station_status` |
| `is_renting`, `is_returning` | station_status | Whether the station currently allows renting / returning | `station_status` |
| `is_installed`, `vehicle_types_available` | station_status | Station installed flag; bikes split by type (e-bike / bike) | Not stored |

- Number of stations: 79 (capacity from 15 to 29, mean 18.9).
- `ttl`: 0 in `gbfs.json`, `station_information` and `station_status` (data is live, no minimum wait). The collector still uses `EVERY_SECONDS` (300) and never polls faster than `max(ttl, EVERY_SECONDS)`.
- Anything surprising:
  - `ttl` is 0, not 60 as in the mock feed.
  - Every station changed `last_reported` within one minute (79 of 79), although only 18 changed their number of bikes, so `last_reported` is refreshed even when nothing changed.
  - 18 of 79 stations have `num_bikes_available + num_docks_available` below `capacity` (usually by 1 to 3): broken docks or bikes under maintenance are not counted as either.

## 3. Tables

- **`stations`**: Stores one row per station with `station_id` (`TEXT`) as the primary key, along with `name` (`TEXT`), `lat` (`FLOAT`), `lon` (`FLOAT`), and `capacity` (`INTEGER`).
- **`station_status`**: Stores one row per station and reporting moment, with `station_id` (`TEXT`, foreign key referencing `stations`), `last_reported` (`TIMESTAMPTZ`, converted from the feed's Unix timestamp), `num_bikes_available` (`INTEGER`), `num_docks_available` (`INTEGER`), `is_renting` (`BOOLEAN`), and `is_returning` (`BOOLEAN`).

### Primary key of `station_status`

We chose the primary key (station_id, last_reported) because a single snapshot is uniquely identified by the station and the timestamp when that station reported its status. This prevents storing the same snapshot twice.

## 4. Docker

The collector runs using Docker Compose with two services defined in `docker-compose.yml`:
- **`db`**: PostgreSQL 16 (`postgres:16`), exposed on port `5432`, which stores the database persistently in the named Docker volume `pgdata`.
- **`collector`**: Python 3.12 container built from `Dockerfile` that runs `collector.py` every 300 seconds (`EVERY_SECONDS=300`).

### Useful commands
- **Build and start in the background:** `docker compose up -d --build`
- **Follow container or file logs:** `docker compose logs -f collector` or `tail -f logs/collector.log`
- **Stop containers without losing data:** `docker compose stop` or `docker compose down` (the `pgdata` volume keeps all collected rows; avoid `docker compose down -v`, which removes the volume).

### Error handling, restarts, and storage
- **Restarts:** Both containers use `restart: unless-stopped`, so Docker automatically restarts them if they crash or after a system reboot. Inside `collector.py`, database connection failures at start-up are retried in a loop, and any HTTP, JSON, or database error during a round is caught and logged without stopping the process.
- **Data and logs:** All tables (`stations` and `station_status`) persist inside the `pgdata` volume, while the execution log is written to `./logs/collector.log` on the host via a bind mount.

## 5. 24-hour check

The collector ran from `2026-12-05 11:08:39+00` to `2026-12-07 11:31:09+00` (~48 hours elapsed, continuous polling until 2026-12-06 13:13 UTC; after that, irregular and sporadic rounds due to host suspension), recording 79 stations per round (12 rounds per full hour = 948 rows/hour). The last 50 lines of the log are saved in [`logs/collector_sample.log`](logs/collector_sample.log).

### Query

```sql
SET TIME ZONE 'UTC';
SELECT
    date_trunc('hour', last_reported) AS hour_utc,
    COUNT(*)                          AS rows,
    ROUND(COUNT(*) / 79.0, 1)         AS approx_rounds
FROM station_status
GROUP BY 1
ORDER BY 1;
```
### Results (UTC)

| `hour_utc` | `rows` | `approx_rounds` |
| :--- | :---: | :---: |
| `2026-12-05 11:00:00+00` | 790 | 10.0 |
| `2026-12-05 12:00:00+00` | 948 | 12.0 |
| `2026-12-05 13:00:00+00` | 395 | 5.0 |
| `2026-12-05 14:00:00+00` | 711 | 9.0 |
| `2026-12-05 15:00:00+00` | 948 | 12.0 |
| `2026-12-05 16:00:00+00` | 948 | 12.0 |
| `2026-12-05 17:00:00+00` | 948 | 12.0 |
| `2026-12-05 18:00:00+00` | 948 | 12.0 |
| `2026-12-05 19:00:00+00` | 948 | 12.0 |
| `2026-12-05 20:00:00+00` | 948 | 12.0 |
| `2026-12-05 21:00:00+00` | 948 | 12.0 |
| `2026-12-05 22:00:00+00` | 474 | 6.0 |
| `2026-12-05 23:00:00+00` | 869 | 11.0 |
| `2026-12-06 00:00:00+00` | 948 | 12.0 |
| `2026-12-06 01:00:00+00` | 948 | 12.0 |
| `2026-12-06 02:00:00+00` | 948 | 12.0 |
| `2026-12-06 03:00:00+00` | 948 | 12.0 |
| `2026-12-06 04:00:00+00` | 948 | 12.0 |
| `2026-12-06 05:00:00+00` | 948 | 12.0 |
| `2026-12-06 06:00:00+00` | 948 | 12.0 |
| `2026-12-06 07:00:00+00` | 948 | 12.0 |
| `2026-12-06 08:00:00+00` | 948 | 12.0 |
| `2026-12-06 09:00:00+00` | 948 | 12.0 |
| `2026-12-06 10:00:00+00` | 948 | 12.0 |
| `2026-12-06 11:00:00+00` | 948 | 12.0 |
| `2026-12-06 12:00:00+00` | 948 | 12.0 |
| `2026-12-06 13:00:00+00` | 790 | 10.0 |
| `2026-12-06 14:00:00+00` | 474 | 6.0 |
| `2026-12-06 15:00:00+00` | 158 | 2.0 |
| `2026-12-06 16:00:00+00` | 158 | 2.0 |
| `2026-12-06 18:00:00+00` | 79 | 1.0 |
| `2026-12-06 21:00:00+00` | 79 | 1.0 |
| `2026-12-06 22:00:00+00` | 79 | 1.0 |
| `2026-12-07 04:00:00+00` | 79 | 1.0 |
| `2026-12-07 08:00:00+00` | 79 | 1.0 |
| `2026-12-07 10:00:00+00` | 79 | 1.0 |
| `2026-12-07 11:00:00+00` | 158 | 2.0 |

Gap explanation: All missing or incomplete hours are due to the host computer being suspended while the collector was running in Docker. This interrupted polling, causing missing rounds and irregular collection intervals.

## 6. Analysis

(One or two lines per question with the main result. The queries are in `sql/` and the results in `notebooks/E5_analysis.ipynb`.)

## 7. Use of AI

(Tools you used, for what, and how you checked the results.)

## 8. Evidence

| Item | Where it can be seen |
|---|---|
| Feed explored | Section 2 · [E5_explore_feed.ipynb](notebooks/E5_explore_feed.ipynb) |
| Tables and primary key | [schema.sql](schema.sql) · section 3 |
| Collector | [collector.py](collector.py) · [collector_sample.log](logs/collector_sample.log) |
| Docker | Section 4 |
| 24 hours of collection | Section 5 |
| Idempotent load | [E5_analysis.ipynb](notebooks/E5_analysis.ipynb), section 1 |
| Questions 1–8 | [sql/](sql/) · [E5_analysis.ipynb](notebooks/E5_analysis.ipynb), section 2 |
| Collaboration | (link to the board) · (link to the merged pull requests) |
