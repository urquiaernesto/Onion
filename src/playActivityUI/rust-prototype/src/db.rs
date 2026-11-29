//! PROTOTYPE. play_activity_find_all from `src/playActivity/playActivityDB.h`,
//! through `rusqlite` with SQLite compiled in.

use rusqlite::Connection;

pub struct Entry {
    pub name: String,
    pub file_path: Option<String>,
    pub play_count: i32,
    pub play_time_total: i32,
    pub play_time_average: i32,
}

const SCHEMA: &str = "
DROP TABLE IF EXISTS rom;
CREATE TABLE rom(id INTEGER PRIMARY KEY, type TEXT, name TEXT, file_path TEXT, image_path TEXT, created_at INTEGER DEFAULT (strftime('%s', 'now')), updated_at INTEGER);
CREATE UNIQUE INDEX rom_id_index ON rom(id);
DROP TABLE IF EXISTS play_activity;
CREATE TABLE play_activity(rom_id INTEGER, play_time INTEGER, created_at INTEGER DEFAULT (strftime('%s', 'now')), updated_at INTEGER);
CREATE INDEX play_activity_rom_id_index ON play_activity(rom_id);";

// The same statement the C runs.
const FIND_ALL: &str = "SELECT * FROM (
    SELECT rom.id, rom.type, rom.name, rom.file_path,
           COUNT(play_activity.ROWID) AS play_count_total,
           SUM(play_activity.play_time) AS play_time_total,
           SUM(play_activity.play_time)/COUNT(play_activity.ROWID) AS play_time_average,
           datetime(MIN(play_activity.created_at), 'unixepoch') AS first_played_at,
           datetime(MAX(play_activity.created_at), 'unixepoch') AS last_played_at
    FROM rom LEFT JOIN play_activity ON rom.id = play_activity.rom_id
    GROUP BY rom.id)
WHERE play_time_total > 60
ORDER BY play_time_total DESC;";

pub fn find_all(root: &str) -> rusqlite::Result<Vec<Entry>> {
    let dir = format!("{root}/mnt/SDCARD/Saves/CurrentProfile/play_activity");
    let file = format!("{dir}/play_activity_db.sqlite");
    let existed = std::path::Path::new(&file).is_file();
    let _ = std::fs::create_dir_all(&dir);

    let db = Connection::open(&file)?;
    if !existed {
        db.execute_batch(SCHEMA)?;
    }
    let mut stmt = db.prepare(FIND_ALL)?;
    let rows = stmt.query_map([], |row| {
        Ok(Entry {
            name: row.get::<_, Option<String>>(2)?.unwrap_or_default(),
            file_path: row.get(3)?,
            play_count: row.get::<_, Option<i64>>(4)?.unwrap_or(0) as i32,
            play_time_total: row.get::<_, Option<i64>>(5)?.unwrap_or(0) as i32,
            play_time_average: row.get::<_, Option<i64>>(6)?.unwrap_or(0) as i32,
        })
    })?;
    rows.collect()
}
