import os
import psycopg2
import time
import logging
import requests

# load env
GBFS_URL = os.getenv('GBFS_URL',"")
DATABASE_URL = os.getenv('DATABASE_URL',"").replace("postgresql+psycopg2://", "postgresql://")
EVERY_SECONDS = int(os.getenv('EVERY_SECONDS',"300"))


# logs
os.makedirs("logs", exist_ok=True)
logging.basicConfig(filename="logs/collector.log", level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")

HEADERS = {"User-Agent": "sbd-e5-bike-collector"}
def get_url(url):
    r = requests.get(url, headers=HEADERS, timeout=10)
    r.raise_for_status()
    return r.json()

# connect to db , if it fails wait 3 seconds to try again
while True:
    try:
        conn = psycopg2.connect(DATABASE_URL)
        logging.info("Connect to db")
        break
    except Exception as e:
        logging.error("Error to connect to db")
        time.sleep(3)

# feed the urls

data = get_url(GBFS_URL)

ttl = data["ttl"]
feeds_list = next(iter(data["data"].values()))["feeds"]

feeds_dict = {f["name"]: f["url"] for f in feeds_list}
logging.info(f"Feeds discovered (ttl={ttl}s): {list(feeds_dict.keys())}")
# create tables

with open(file="schema.sql",mode="r") as f:
    schema_sql = f.read()

cursor = conn.cursor()

cursor.execute(schema_sql)

conn.commit()
logging.info("Tables verified/created")

# stations information
station_data = get_url(feeds_dict["station_information"])
stations = station_data["data"]["stations"]


consult = """
    INSERT INTO stations (station_id, name, lat, lon, capacity)
    VALUES (%s, %s, %s, %s, %s)
    ON CONFLICT (station_id) DO UPDATE SET 
    name = EXCLUDED.name, 
    lat = EXCLUDED.lat, 
    lon = EXCLUDED.lon, 
    capacity = EXCLUDED.capacity;
"""
for st in stations:
    cursor.execute(
        consult,
        (
            str(st["station_id"]),
            st["name"],
            float(st["lat"]),
            float(st["lon"]),
            int(st["capacity"]),
        ),
    )
conn.commit()
logging.info(f"Loaded/updated {len(stations)} stations")
cursor.close()
conn.close()

