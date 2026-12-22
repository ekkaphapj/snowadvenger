-- Antarctic Snow Cruiser accounts (Cloudflare D1 / SQLite)
-- Co-op rooms live in Durable Objects (src/room.js) and use no D1 tables.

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
