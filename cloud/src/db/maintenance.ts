import {
  dayKeyBefore,
  PRESENCE_TTL_MS,
  SYNC_TOMBSTONE_RETENTION_MS,
  USAGE_RETENTION_DAYS,
} from "../limits";
import { SQL } from "./sql";

/**
 * Deletes data whose TTL expired. Called by the daily Cron Trigger; the bind
 * values are the only inputs, so the batch stays fully parameterized.
 */
export async function runCleanup(db: D1Database, now: number): Promise<void> {
  await db.batch([
    db.prepare(SQL.messageExpired.sql).bind(now),
    db.prepare(SQL.jamRoomExpired.sql).bind(now),
    db
      .prepare(SQL.presenceExpired.sql)
      .bind(now - PRESENCE_TTL_MS),
    db
      .prepare(SQL.syncTombstoneCleanup.sql)
      .bind(now - SYNC_TOMBSTONE_RETENTION_MS),
    db
      .prepare(SQL.usageDailyExpired.sql)
      .bind(dayKeyBefore(now, USAGE_RETENTION_DAYS)),
    db.prepare(SQL.sessionExpired.sql).bind(now),
  ]);
}
