# E5 · Bike collector

Members: **A** = (name, GitHub user) · **B** = (name, GitHub user)

Project board: (link) · Merged pull requests: (link to the Pull requests tab with the filter `is:pr is:merged`)

## 1. How to run

(Steps to start PostgreSQL and the collector with Docker, and to run the notebooks. Someone who has never seen the project must be able to follow them.)

## 2. The feed

(From `notebooks/E5_explore_feed.ipynb`: the table of fields, number of stations, `ttl`.)

## 3. Tables

- **`stations`**: Stores one row per station with `station_id` (`TEXT`) as the primary key, along with `name` (`TEXT`), `lat` (`FLOAT`), `lon` (`FLOAT`), and `capacity` (`INTEGER`).
- **`station_status`**: Stores one row per station and reporting moment, with `station_id` (`TEXT`, foreign key referencing `stations`), `last_reported` (`TIMESTAMPTZ`, converted from the feed's Unix timestamp), `num_bikes_available` (`INTEGER`), `num_docks_available` (`INTEGER`), `is_renting` (`BOOLEAN`), and `is_returning` (`BOOLEAN`).

### Primary key of `station_status`

We chose the primary key (station_id, last_reported) because a single snapshot is uniquely identified by the station and the timestamp when that station reported its status. This prevents storing the same snapshot twice.

## 4. Docker

(How the collector runs in Docker, what happens after an error or a reboot, where the data and the log are.)

## 5. 24-hour check

(The query that counts snapshots per hour, its result as a table, and the explanation of any hour with fewer rows than expected. The end of the log is in `logs/collector_sample.log`.)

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
