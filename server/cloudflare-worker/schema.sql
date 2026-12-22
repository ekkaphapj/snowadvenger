-- Antarctic Snow Cruiser Auth + Co-op Multiplayer Schema (Cloudflare D1 / SQLite)

CREATE TABLE IF NOT EXISTS users (
    phone TEXT PRIMARY KEY,
    pin_hash TEXT NOT NULL,
    pin_salt TEXT NOT NULL,
    display_name TEXT NOT NULL,
    expeditions_won INTEGER NOT NULL DEFAULT 0,
    best_distance REAL NOT NULL DEFAULT 0.0,
    created_at INTEGER NOT NULL,
    last_login INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS rooms (
    code TEXT PRIMARY KEY,
    host_id TEXT NOT NULL,
    driver_id TEXT NOT NULL DEFAULT '',
    driver_name TEXT NOT NULL DEFAULT '',
    vx REAL NOT NULL DEFAULT 0.0,
    vy REAL NOT NULL DEFAULT 0.0,
    vz REAL NOT NULL DEFAULT 0.0,
    heading REAL NOT NULL DEFAULT 0.0,
    speed REAL NOT NULL DEFAULT 0.0,
    pitch REAL NOT NULL DEFAULT 0.0,
    roll REAL NOT NULL DEFAULT 0.0,
    fuel REAL NOT NULL DEFAULT 100.0,
    reserve_fuel REAL NOT NULL DEFAULT 25.0,
    food INTEGER NOT NULL DEFAULT 6,
    spare_parts INTEGER NOT NULL DEFAULT 5,
    spare_tires INTEGER NOT NULL DEFAULT 1,
    medkits INTEGER NOT NULL DEFAULT 2,
    flares INTEGER NOT NULL DEFAULT 2,
    hull REAL NOT NULL DEFAULT 100.0,
    engine REAL NOT NULL DEFAULT 100.0,
    tires REAL NOT NULL DEFAULT 100.0,
    heater_level INTEGER NOT NULL DEFAULT 1,
    headlights_on INTEGER NOT NULL DEFAULT 1,
    cruiser_door_open INTEGER NOT NULL DEFAULT 0,
    weather INTEGER NOT NULL DEFAULT 0,
    storm_intensity REAL NOT NULL DEFAULT 0.0,
    aurora_intensity REAL NOT NULL DEFAULT 0.65,
    time_of_day REAL NOT NULL DEFAULT 8.5,
    doors_json TEXT NOT NULL DEFAULT '{}',
    looted_json TEXT NOT NULL DEFAULT '{}',
    last_flare_json TEXT NOT NULL DEFAULT '',
    updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS players (
    room_code TEXT NOT NULL,
    player_id TEXT NOT NULL,
    name TEXT NOT NULL,
    mode INTEGER NOT NULL DEFAULT 0,
    lx REAL NOT NULL DEFAULT 0.65,
    ly REAL NOT NULL DEFAULT 1.28,
    lz REAL NOT NULL DEFAULT 0.10,
    wx REAL NOT NULL DEFAULT 7.4,
    wy REAL NOT NULL DEFAULT 0.0,
    wz REAL NOT NULL DEFAULT 1.0,
    yaw REAL NOT NULL DEFAULT 0.0,
    anim TEXT NOT NULL DEFAULT 'idle',
    room_name TEXT NOT NULL DEFAULT '',
    status_text TEXT NOT NULL DEFAULT '',
    is_sleeping INTEGER NOT NULL DEFAULT 0,
    last_seen INTEGER NOT NULL,
    PRIMARY KEY (room_code, player_id)
);

CREATE TABLE IF NOT EXISTS events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    room_code TEXT NOT NULL,
    actor_name TEXT NOT NULL,
    action TEXT NOT NULL,
    message TEXT NOT NULL,
    created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_players_room ON players(room_code, last_seen);
CREATE INDEX IF NOT EXISTS idx_events_room ON events(room_code, id);
