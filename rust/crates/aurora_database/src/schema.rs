//! Esquema y migraciones. Es byte a byte el SQL que escribía drift
//! (`LibraryDatabase` en Dart hasta la v1.4.0): una base creada por la versión
//! anterior se abre sin cambios.

use rusqlite::Connection;

use crate::error::{DatabaseError, Result};

pub const SCHEMA_VERSION: i64 = 4;

/// Version stamped by a development build that added the playlist detail
/// columns as a migration. Its layout is compatible, so it is stamped back.
const DEVELOPMENT_VERSION: i64 = 5;

const BASE_TABLES: [&str; 5] = [
    "CREATE TABLE tracks (id TEXT PRIMARY KEY, data TEXT NOT NULL)",
    "CREATE TABLE favorites (track_id TEXT PRIMARY KEY)",
    "CREATE TABLE playlists (id TEXT PRIMARY KEY, name TEXT NOT NULL, tracks TEXT NOT NULL)",
    "CREATE TABLE history (track_id TEXT PRIMARY KEY, played_at INTEGER NOT NULL)",
    "CREATE TABLE downloads (id TEXT PRIMARY KEY, data TEXT NOT NULL)",
];

const VECTOR_TABLES: [&str; 2] = [
    "CREATE TABLE IF NOT EXISTS track_vectors (track_key TEXT PRIMARY KEY, \
     track TEXT NOT NULL, dims INTEGER NOT NULL, vector BLOB NOT NULL, \
     updated_at INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS taste_profile (id INTEGER PRIMARY KEY \
     CHECK (id = 1), dims INTEGER NOT NULL, vector BLOB NOT NULL, \
     updated_at INTEGER NOT NULL)",
];

const FOLLOW_TABLES: [&str; 2] = [
    "CREATE TABLE IF NOT EXISTS followed_artists (browse_id TEXT PRIMARY KEY, \
     name TEXT NOT NULL, image_url TEXT, followed_at INTEGER NOT NULL, \
     last_release_id TEXT, last_release_title TEXT, \
     known_releases TEXT NOT NULL DEFAULT '[]', checked_at INTEGER)",
    "CREATE TABLE IF NOT EXISTS new_releases (release_id TEXT PRIMARY KEY, \
     artist_id TEXT NOT NULL, artist_name TEXT NOT NULL, title TEXT NOT NULL, \
     subtitle TEXT NOT NULL, artwork_url TEXT, detected_at INTEGER NOT NULL)",
];

const SYNC_TABLES: [&str; 1] = [
    "CREATE TABLE IF NOT EXISTS sync_meta (kind TEXT NOT NULL, key TEXT NOT NULL, \
     updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0, \
     dirty INTEGER NOT NULL DEFAULT 1, PRIMARY KEY (kind, key))",
];

/// Optional playlist details, added without a version bump: older builds share
/// the data directory, refuse newer versions, and name the columns they write,
/// so they keep these values. NULL means "never set".
const PLAYLIST_DETAIL_COLUMNS: [&str; 2] = ["description", "origin"];

fn add_playlist_detail_columns(conn: &Connection) -> Result<()> {
    for column in PLAYLIST_DETAIL_COLUMNS {
        let present: bool = conn.query_row(
            "SELECT EXISTS(SELECT 1 FROM pragma_table_info('playlists') WHERE name=?)",
            [column],
            |row| row.get(0),
        )?;
        if !present {
            conn.execute(
                &format!("ALTER TABLE playlists ADD COLUMN {column} TEXT"),
                [],
            )?;
        }
    }
    Ok(())
}

fn run(conn: &Connection, statements: &[&str]) -> Result<()> {
    for statement in statements {
        conn.execute(statement, [])?;
    }
    Ok(())
}

/// Brings the database to [`SCHEMA_VERSION`] with every column, in one
/// transaction.
pub fn migrate(conn: &mut Connection) -> Result<()> {
    let version: i64 = conn.query_row("PRAGMA user_version", [], |row| row.get(0))?;
    if version > SCHEMA_VERSION && version != DEVELOPMENT_VERSION {
        return Err(DatabaseError::TooNew(version));
    }
    let tx = conn.transaction()?;
    if version == 0 {
        run(&tx, &BASE_TABLES)?;
        run(&tx, &VECTOR_TABLES)?;
        run(&tx, &FOLLOW_TABLES)?;
        run(&tx, &SYNC_TABLES)?;
    } else {
        if version < 2 {
            run(&tx, &VECTOR_TABLES)?;
        }
        if version < 3 {
            run(&tx, &FOLLOW_TABLES)?;
        }
        if version < 4 {
            run(&tx, &SYNC_TABLES)?;
        }
    }
    add_playlist_detail_columns(&tx)?;
    tx.execute_batch(
        "CREATE TABLE IF NOT EXISTS listen_counts (
           scope TEXT NOT NULL, device TEXT NOT NULL, track_id TEXT NOT NULL,
           plays INTEGER NOT NULL CHECK(plays>0), last_ms INTEGER NOT NULL CHECK(last_ms>=0),
           PRIMARY KEY(scope,device,track_id));
         CREATE TABLE IF NOT EXISTS listen_events (
           scope TEXT NOT NULL, device TEXT NOT NULL, track_id TEXT NOT NULL,
           seq INTEGER NOT NULL CHECK(seq>0), played_ms INTEGER NOT NULL CHECK(played_ms>=0),
           PRIMARY KEY(scope,device,track_id,seq));
         CREATE INDEX IF NOT EXISTS listen_recent ON listen_events
           (scope,played_ms DESC,device,track_id,seq);
         CREATE TABLE IF NOT EXISTS previous_history AS SELECT * FROM history;",
    )?;
    tx.execute_batch(&format!("PRAGMA user_version = {SCHEMA_VERSION}"))?;
    tx.commit()?;
    Ok(())
}
