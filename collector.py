import os
from dotenv import load_dotenv
import psycopg2
import time
import logging
import requests
load_dotenv()

# load env
GBFS_URL = os.getenv('GBFS_URL')
DATABASE_URL = os.getenv('DATABASE_URL')
EVERY_SECONDS = int(os.getenv('EVERY_SECONDS',"300"))

HEADERS = {"User-Agent": "sbd-e5-bike-collector"}
def get_url(url):
    r = requests.get(GBFS_URL, headers=HEADERS, timeout=10)
    r.raise_for_status()
    return r.json()
# connect to db , if it fails wait 3 seconds to try again
while True:
    try:
        conn = psycopg2.connect(DATABASE_URL)
        break
    except Exception as e:
        time.sleep(3)

# feed the urls

data = get_url(GBFS_URL)

ttl = data["ttl"]
feeds_list = next(iter(data["data"].values()))["feeds"]

feeds_dict = {f["name"]: f["url"] for f in feeds_list}

# create tables

with open(file="schema.sql",mode="r") as f:
    schema_sql = f.read()

cursor = conn.cursor()

cursor.execute(schema_sql)

conn.commit()


# stations information
station_data = get_url(feeds_dict["station_information"])

consult = ("""INSERT INTO stations (station_id, name, lat, lon, capacity) VALUES (%s, %s, %s, %s, %s)
""",station_data["id"])
# logs
os.makedirs("logs", exist_ok=True)

logging.basicConfig()