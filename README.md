# E5 · Bike collector

Members: **A** = David Manuel Marín Martínez ([@davidfernandowirtz](https://github.com/davidfernandowirtz)) · **B** = Raúl Antelo Ramírez ([@Raul-Antelo](https://github.com/Raul-Antelo))

Project board: [davidfernandowirtz/projects/1](https://github.com/users/davidfernandowirtz/projects/1) · Merged pull requests: [is:pr is:merged](https://github.com/davidfernandowirtz/e5-bike-collector/pulls?q=is%3Apr+is%3Amerged)

## 1. How to run

**Requirements:** [Docker Desktop](https://www.docker.com/products/docker-desktop/) (with Docker Compose), Python 3.12 and Git.

### 1.1 Start PostgreSQL and the collector

```bash
git clone https://github.com/davidfernandowirtz/e5-bike-collector.git
cd e5-bike-collector
docker compose up -d --build
```

This starts two containers (see [section 4](#4-docker)):

- `db`: PostgreSQL 16 on `localhost:5432` (user, password and database: `bikes`).
- `collector`: reads the BiciCoruña feed from `gbfs.json` every 300 seconds and stores it in the `stations` and `station_status` tables.

Check that it works:

```bash
docker compose ps                      # both containers must be "running"
docker compose logs -f collector       # one "Round OK: received 79 rows, inserted 79" line every 5 minutes
docker compose exec db psql -U bikes -d bikes -c "SELECT count(*) FROM station_status;"
```

The feed URL, the database URL and the interval are set in `docker-compose.yml` (`GBFS_URL`, `DATABASE_URL`, `EVERY_SECONDS`). To test without the real feed, run `python mock_gbfs.py` and set `GBFS_URL=http://host.docker.internal:8001/gbfs.json`.

To stop the containers without losing data, run `docker compose stop` or `docker compose down`. Do not use `docker compose down -v`, because it deletes the `pgdata` volume.

### 1.2 Run the notebooks

The `db` container must be running. In another terminal, from the project folder:

```bash
python -m venv .venv
source .venv/bin/activate              # Windows (PowerShell): .venv\Scripts\Activate.ps1
pip install -r requirements.txt
jupyter notebook notebooks/
```

- [`E5_explore_feed.ipynb`](notebooks/E5_explore_feed.ipynb) reads the live feed and needs only internet access, not the database.
- [`E5_analysis.ipynb`](notebooks/E5_analysis.ipynb) connects to `localhost:5432`. Use **Kernel → Restart & Run All**. Section 1 loads the sample week from `data/` into `sample_stations` and `sample_status`, and section 2 runs every query in `sql/`. Q1–Q7 only need the sample. Q8a and Q8b use the `station_status` and `stations` tables, so they only return rows after the collector has been running.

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

### Gap explanation

The table groups rows by `last_reported`, the timestamp each station sends in the feed (API clock). It is not the time the collector took the snapshot. The log timestamps come from the container clock. Each `inserted 79` line in the log is a round that was actually stored (`inserted` is summed from `cursor.rowcount`), so every round in the log appears in the table.

Hours with fewer than 948 rows:

| Hour(s) (UTC) | Rows | Cause |
| :--- | :---: | :--- |
| 2026-12-05 11:00 | 790 | **Start of collection.** The collector started at 11:08, so the hour is incomplete by definition. |
| 2026-12-05 13:00 · 14:00 · 22:00 · 23:00 | 395 · 711 · 474 · 869 | **Not verifiable from the log sample.** These rounds fall outside the 50 lines saved in `collector_sample.log`. The most likely cause is the same host suspension/sleep described below, but we cannot confirm it. |
| 2026-12-06 13:00 · 14:00 | 790 · 474 | **Irregular intervals.** From 13:13 to 15:04 the rounds are 11, 7, 7, 9, 17, 6.5 and 19 minutes apart instead of 5. The host was entering and leaving sleep, so the `time.sleep()` between rounds lasted longer than configured. |
| 2026-12-06 15:00 → 2026-12-07 10:00 | 0–158 | **Host suspended.** After 15:04 only sporadic rounds were captured (15:55, 16:00, 16:22, 17:49, 21:38, 22:25, 03:34, 08:21, 10:22). The computer running Docker Desktop was suspended, which froze the collector container. On each wake-up it ran one round and the host went back to sleep. Hours with no rounds at all are missing from the table. |
| 2026-12-07 11:00 | 158 | **End of collection.** Two rounds (11:26 and 11:31), then the collector was stopped. |

**Hour offset between log and table.** Two rounds appear in a different hour in the log and in the table: the log has a round at 17:49 (06/12) and another at 03:34 (07/12), but the table shows them under 18:00 and 04:00. Because the table uses `last_reported` (API time) and the log uses the container clock, this means the container clock was behind real time after waking from suspension, by at least 11 and 26 minutes respectively. This is a known WSL2 behaviour: the VM clock is not resynchronised immediately after the host resumes. No data was lost; only the log timestamps of those two rounds are inaccurate.

## 6. Analysis

The queries are in [`sql/`](sql/) and the results in [`notebooks/E5_analysis.ipynb`](notebooks/E5_analysis.ipynb). Questions 1–7 use the sample week (`sample_status`, 25 stations, 2026-04-06 to 2026-04-12, 49,740 rows). Q8a and Q8b use our own collected data (`station_status` and `stations`, 79 stations).

| Q | Main result |
|---|---|
| [Q1](sql/q1_latest_status.sql) Latest status | Every station's latest snapshot is from 2026-04-12 23:55 UTC. Central and coastal stations (Obelisco, Ciudad Vieja, Oza) are 100% full, while peripheral and uphill stations (A Falperra, Castrillón, Eirís) are empty (0%). |
| [Q2](sql/q2_often_empty.sql) Often empty | A Falperra (16.62% of its snapshots), Palexco (16.57%) and Cuatro Camiños (16.52%) are most often empty, followed by Agra do Orzán (15.86%) and Eirís (15.76%). The top 5 has no ties. With a tie, `RANK` would give the tied stations the same position and skip the next one. |
| [Q3](sql/q3_biggest_drop.sql) Biggest drop | The biggest 5-minute drop is 4 bikes (stations 14 and 10). After that, 119 drops of 3 bikes are tied, so places 3–5 depend on the tie-breaker. |
| [Q4](sql/q4_daily_profile.sql) Daily profile | On weekdays, availability falls with the morning commute, from 50.2% at 06:00 to 36.4% at 09:00, and then recovers. At weekends the lowest point comes earlier (38.2% at 06:00), and availability climbs to 57.4% by 14:00. |
| [Q5](sql/q5_moving_average.sql) Moving average | Both windows give the same values until the gap (12:55–15:00 on 9 April). At 15:00, `ROWS` still averages the last 13 rows, including data from before 13:00 (9.62 bikes). `RANGE` only uses the last hour of real time (1 row, 11 bikes), so `RANGE` is the right choice when there are gaps. |
| [Q6](sql/q6_gaps.sql) Gaps | The week has one gap: nothing was stored from 9 April 12:55 to 15:00 (2 h 05 min, 24 missing rounds). |
| [Q7](sql/q7_emptied.sql) Emptied | Agra do Orzán became empty most often (72 times, about 10 a day), followed by Riazor (66) and Elviña (64). A Falperra, Zalaeta and Palexco tie for 8th place, and `RANK` then skips to 11th. |
| [Q8a](sql/q8a_own_question.sql) Turnover (A) | Over 300 valid 5-minute intervals, Puerta Real has the highest turnover (377 movements: 194 taken, 183 returned), followed by Plaza de Pontevedra (292) and Obelisco (284). Torre de Hércules and Plaza de Tabacos tie for 4th place (254 each). |
| [Q8b](sql/q8b_own_question.sql) Longest empty spell (B) | 53 of the 79 stations were empty at least once. We discard spells that cross the collector gaps. The longest real spell is Agrela I, empty from 23:24 on 2026-12-05 to 09:02 on 2026-12-06 (9 h 38 min, 116 snapshots), followed by Agrela II (8 h 32 min), Marineda (7 h 54 min) and Sardiñeira-Intermodal (7 h 03 min). All four happen overnight. |

## 7. Use of AI

- **Tools:** Claude (Claude Code).
- **What we used it for:** Only as a coding assistant: help writing and fixing the Python (collector, notebook) and the SQL queries. The design decisions, the analysis and the interpretation of the results are our own.
- **How we checked the results:** We ran every query against PostgreSQL in `E5_analysis.ipynb` and compared the output with the comment in each `.sql` file. We checked edge cases by hand (ties in `RANK`, the 12:55–15:00 gap in Q5 and Q6, and spells crossing collector gaps in Q8b). We checked the 24-hour run (section 5) against `logs/collector_sample.log`. We did not keep any AI-generated code that we did not understand or could not test.

## 8. Evidence

| Item | Where it can be seen |
|---|---|
| Feed explored | [Section 2](#2-the-feed) · [E5_explore_feed.ipynb](notebooks/E5_explore_feed.ipynb) |
| Tables and primary key | [schema.sql](schema.sql) · [section 3](#3-tables) |
| Collector | [collector.py](collector.py) · [collector_sample.log](logs/collector_sample.log) |
| Docker | [docker-compose.yml](docker-compose.yml) · [Dockerfile](Dockerfile) · [section 4](#4-docker) |
| 24 hours of collection | [Section 5](#5-24-hour-check) (hourly query and table, with the gaps explained) · [collector_sample.log](logs/collector_sample.log) |
| Idempotent load | [E5_analysis.ipynb](notebooks/E5_analysis.ipynb), section 1 (`INSERT ... ON CONFLICT DO NOTHING` run twice; the second run inserts 0 rows) |
| Questions 1–8 | [sql/](sql/) · [E5_analysis.ipynb](notebooks/E5_analysis.ipynb), section 2 · [section 6](#6-analysis) |
| Collaboration | [Project board](https://github.com/users/davidfernandowirtz/projects/1) · [Merged pull requests](https://github.com/davidfernandowirtz/e5-bike-collector/pulls?q=is%3Apr+is%3Amerged) |
