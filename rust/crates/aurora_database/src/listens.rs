use crate::{library::mark, now_ms, Library, Result};
use rusqlite::{params, Connection};

pub(crate) fn upsert_history(conn: &Connection, id: &str, ms: i64) -> Result<()> {
    conn.execute("INSERT INTO history VALUES (?,?) ON CONFLICT(track_id) DO UPDATE SET played_at=excluded.played_at",params![id,ms])?;
    Ok(())
}

fn trim(conn: &Connection, scope: &str) -> Result<()> {
    conn.execute(
        "DELETE FROM listen_events WHERE rowid IN (SELECT rowid FROM listen_events
        WHERE scope=? ORDER BY played_ms DESC,device,track_id,seq LIMIT -1 OFFSET 500)",
        [scope],
    )?;
    Ok(())
}

impl Library {
    pub fn record_listen(&self, scope: &str, device: &str, track: &str) -> Result<()> {
        let mut conn = self.conn()?;
        let tx = conn.transaction()?;
        let id: String = tx.query_row("SELECT json_extract(?1,'$.id') WHERE length(trim(json_extract(?1,'$.id')))>0 AND length(trim(?2))>0",[track,device],|r|r.get(0))?;
        let ms = now_ms();
        tx.execute("INSERT OR IGNORE INTO tracks VALUES (?,?)", [&id, track])?;
        upsert_history(&tx, &id, ms)?;
        let seq: i64 = tx.query_row(
            "INSERT INTO listen_counts VALUES (?,?,?,1,?) ON CONFLICT(scope,device,track_id)
            DO UPDATE SET plays=plays+1,last_ms=excluded.last_ms RETURNING plays",
            params![scope, device, id, ms],
            |r| r.get(0),
        )?;
        tx.execute(
            "INSERT INTO listen_events VALUES (?,?,?,?,?)",
            params![scope, device, id, seq, ms],
        )?;
        trim(&tx, scope)?;
        mark(&tx, "history", &id, false)?;
        tx.commit()?;
        Ok(())
    }

    pub fn read_listens(&self, scope: &str, top: bool, offset: u32, limit: u32) -> Result<String> {
        let sql = if top {
            "SELECT json_group_array(json_array(json(data),n,ms)) FROM (
               SELECT track_id,sum(plays) n,max(last_ms) ms FROM listen_counts WHERE scope=?
               GROUP BY track_id ORDER BY n DESC,ms DESC,track_id LIMIT ? OFFSET ?
             ) JOIN tracks ON id=track_id"
        } else {
            "SELECT json_group_array(json_array(json(data),1,played_ms)) FROM (
               SELECT data,played_ms FROM listen_events JOIN tracks ON id=track_id WHERE scope=?
               ORDER BY played_ms DESC,device,track_id,seq LIMIT ? OFFSET ?)"
        };
        Ok(self
            .conn()?
            .query_row(sql, params![scope, limit, offset], |r| r.get(0))?)
    }

    pub fn previous_history(&self) -> Result<String> {
        Ok(self.conn()?.query_row("SELECT json_group_array(json_array(json(data),0,played_at)) FROM (
            SELECT data,played_at FROM previous_history JOIN tracks ON id=track_id ORDER BY played_at DESC,track_id LIMIT 100)",[],|r|r.get(0))?)
    }

    pub fn anonymous_plays(&self) -> Result<u64> {
        Ok(self.conn()?.query_row(
            "SELECT coalesce(sum(plays),0) FROM listen_counts WHERE scope=''",
            [],
            |r| r.get(0),
        )?)
    }

    pub fn claim_anonymous_listens(&self, scope: &str) -> Result<()> {
        if scope.trim().is_empty() {
            return Err(rusqlite::Error::InvalidQuery.into());
        }
        let mut conn = self.conn()?;
        let tx = conn.transaction()?;
        tx.execute("INSERT INTO listen_events SELECT ?1,e.device,e.track_id,e.seq+coalesce(c.plays,0),e.played_ms
            FROM listen_events e LEFT JOIN listen_counts c ON c.scope=?1 AND c.device=e.device AND c.track_id=e.track_id WHERE e.scope=''",[scope])?;
        tx.execute("INSERT INTO listen_counts SELECT ?,device,track_id,plays,last_ms FROM listen_counts WHERE scope=''
            ON CONFLICT(scope,device,track_id) DO UPDATE SET plays=plays+excluded.plays,last_ms=max(last_ms,excluded.last_ms)",[scope])?;
        tx.execute("INSERT INTO sync_meta SELECT DISTINCT 'history',track_id,?,0,1 FROM listen_counts WHERE scope=''
            ON CONFLICT(kind,key) DO UPDATE SET updated_at=excluded.updated_at,deleted=0,dirty=1",[now_ms()])?;
        tx.execute_batch(
            "DELETE FROM listen_events WHERE scope=''; DELETE FROM listen_counts WHERE scope='';",
        )?;
        trim(&tx, scope)?;
        tx.commit()?;
        Ok(())
    }

    pub fn export_listens(&self, scope: &str) -> Result<String> {
        Ok(self.conn()?.query_row("SELECT json_object(
            'counts',(SELECT json_group_array(json_array(device,track_id,plays,last_ms)) FROM listen_counts WHERE scope=?1),
            'events',(SELECT json_group_array(json_array(device,track_id,seq,played_ms)) FROM listen_events WHERE scope=?1),
            'tracks',(SELECT json_group_object(id,json(data)) FROM tracks WHERE id IN (SELECT track_id FROM listen_counts WHERE scope=?1)))",[scope],|r|r.get(0))?)
    }

    pub fn import_listens(&self, scope: &str, data: &str) -> Result<()> {
        if scope.trim().is_empty() {
            return Err(rusqlite::Error::InvalidQuery.into());
        }
        let mut conn = self.conn()?;
        let tx = conn.transaction()?;
        tx.execute(
            "INSERT OR IGNORE INTO tracks SELECT key,value FROM json_each(?,'$.tracks')",
            [data],
        )?;
        tx.execute("INSERT INTO listen_counts SELECT ?,value->>0,value->>1,value->>2,value->>3 FROM json_each(?,'$.counts') WHERE true
            ON CONFLICT(scope,device,track_id) DO UPDATE SET plays=excluded.plays,last_ms=excluded.last_ms
            WHERE (excluded.plays,excluded.last_ms)>(plays,last_ms)",[scope,data])?;
        tx.execute("INSERT INTO listen_events SELECT ?,value->>0,value->>1,value->>2,value->>3 FROM json_each(?,'$.events') WHERE true
            ON CONFLICT(scope,device,track_id,seq) DO UPDATE SET played_ms=max(played_ms,excluded.played_ms)",[scope,data])?;
        trim(&tx, scope)?;
        tx.commit()?;
        Ok(())
    }
}
