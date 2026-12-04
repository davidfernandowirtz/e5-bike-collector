import os
import sys
import time
import logging
from datetime import datetime, timezone

import psycopg2
import requests

# load env
GBFS_URL = os.getenv("GBFS_URL", "")
DATABASE_URL = os.getenv("DATABASE_URL", "").replace("postgresql+psycopg2://", "postgresql://")
EVERY_SECONDS = int(os.getenv("EVERY_SECONDS", "300"))
STATIONS_REFRESH_SECONDS = 3600  # refresh station_information once per hour

# logs: to the file and to the console (docker compose logs)
os.makedirs("logs", exist_ok=True)
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[logging.FileHandler("logs/collector.log", encoding="utf-8"), logging.StreamHandler(sys.stdout)],
)

HEADERS = {"User-Agent": "sbd-e5-bike-collector"}


def get_url(url):
    r = requests.get(url, headers=HEADERS, timeout=10)
    r.raise_for_status()
    return r.json()


def connect_db():
    """Connect to the db; if it fails wait 3 seconds and try again, forever."""
    while True:
        try:
            conn = psycopg2.connect(DATABASE_URL)
            logging.info("Connected to db")
            return conn
        except Exception as e:
            logging.error(f"Error connecting to db: {e}")
            time.sleep(3)


def create_tables(conn):
    with open("schema.sql", "r") as f:
        schema_sql = f.read()
    with conn.cursor() as cursor:
        cursor.execute(schema_sql)
    conn.commit()
    logging.info("Tables verified/created")


def discover_feeds():
    """Read gbfs.json (auto-discovery) and return {feed name: url} and its ttl."""
    data = get_url(GBFS_URL)
    feeds_list = next(iter(data["data"].values()))["feeds"]
    feeds = {f["name"]: f["url"] for f in feeds_list}
    logging.info(f"Feeds discovered (ttl={data.get('ttl', 0)}s): {list(feeds.keys())}")
    return feeds, int(data.get("ttl", 0) or 0)


UPSERT_STATION = """
    INSERT INTO stations (station_id, name, lat, lon, capacity)
    VALUES (%s, %s, %s, %s, %s)
    ON CONFLICT (station_id) DO UPDATE SET
    name = EXCLUDED.name,
    lat = EXCLUDED.lat,
    lon = EXCLUDED.lon,
    capacity = EXCLUDED.capacity;
"""


def load_stations(conn, url):
    """Insert/update station_information. Returns the set of known station ids."""
    stations = get_url(url)["data"]["stations"]
    with conn.cursor() as cursor:
        for st in stations:
            cursor.execute(
                UPSERT_STATION,
                (str(st["station_id"]), st["name"], float(st["lat"]), float(st["lon"]), int(st["capacity"])),
            )
    conn.commit()
    logging.info(f"Loaded/updated {len(stations)} stations")
    return {str(st["station_id"]) for st in stations}


INSERT_STATUS = """
    INSERT INTO station_status
        (station_id, last_reported, num_bikes_available, num_docks_available, is_renting, is_returning)
    VALUES (%s, %s, %s, %s, %s, %s)
    ON CONFLICT (station_id, last_reported) DO NOTHING;
"""


def collect_status(conn, url, known_ids):
    """One round: read station_status and insert it. Returns (received, inserted, skipped, ttl)."""
    data = get_url(url)
    stations = data["data"]["stations"]
    received = len(stations)
    inserted = 0
    skipped = 0
    with conn.cursor() as cursor:
        for st in stations:
            station_id = str(st["station_id"])
            # rows without a timestamp or of a station not in `stations` (foreign key) are skipped
            if st.get("last_reported") is None or station_id not in known_ids:
                skipped += 1
                continue
            cursor.execute(
                INSERT_STATUS,
                (
                    station_id,
                    datetime.fromtimestamp(int(st["last_reported"]), tz=timezone.utc),
                    int(st["num_bikes_available"]),
                    int(st["num_docks_available"]),
                    bool(st["is_renting"]),
                    bool(st["is_returning"]),
                ),
            )
            inserted += cursor.rowcount  # 1 if inserted, 0 if it already existed
    conn.commit()
    return received, inserted, skipped, int(data.get("ttl", 0) or 0)


def main():
    conn = connect_db()
    tables_ready = False
    feeds = None
    ttl = 0
    known_ids = set()
    stations_loaded_at = 0.0  # 0 forces a load in the first round

    while True:  # one round per iteration; never stops on an error
        try:
            if conn.closed:
                conn = connect_db()
            if not tables_ready:
                create_tables(conn)
                tables_ready = True
            if feeds is None:
                feeds, ttl = discover_feeds()
            if time.monotonic() - stations_loaded_at >= STATIONS_REFRESH_SECONDS or not known_ids:
                known_ids = load_stations(conn, feeds["station_information"])
                stations_loaded_at = time.monotonic()

            received, inserted, skipped, ttl = collect_status(conn, feeds["station_status"], known_ids)
            msg = f"Round OK: received {received} rows, inserted {inserted}"
            if skipped:
                msg += f", skipped {skipped} (unknown station or no last_reported)"
            logging.info(msg)
        except Exception as e:
            logging.error(f"Round failed: {type(e).__name__}: {e}")
            try:
                conn.rollback()
            except Exception:
                pass  # connection is broken; it is reopened in the next round
            if isinstance(e, (psycopg2.OperationalError, psycopg2.InterfaceError)):
                try:
                    conn.close()
                except Exception:
                    pass

        wait = max(EVERY_SECONDS, ttl)
        time.sleep(wait)


if __name__ == "__main__":
    main()
