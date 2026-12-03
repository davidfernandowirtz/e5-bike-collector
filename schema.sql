CREATE TABLE IF NO EXISTS stations(
    station_id TEXT PRIMARY KEY,
    name TEXT,
    lat FLOAT,
    lon FLOAT,
    capacity INTEGER
);
CREATE TABLE IF NO EXISTS station_status(
    station_id TEXT REFERENCES stations(station_id),
    last_reported timestamptz,
    num_bikes_available INTEGER,
    num_bikes_available INTEGER,
    is_renting BOOLEAN,
    is_returning BOOLEAN,
    PRIMARY KEY (station_id, last_reported)
);