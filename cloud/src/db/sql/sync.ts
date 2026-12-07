import { DAILY_SYNC_POSTS, SYNC_TRIM_LIMITS } from "../../limits";
import { maintenance, owner, type QueryDef } from "../defs";

export const syncQueries = {
  syncSeqEnsure: owner(
    `INSERT INTO sync_seq (user_id, seq)
     SELECT ?1, 0
     WHERE EXISTS (SELECT 1 FROM profiles WHERE user_id = ?1)
     ON CONFLICT(user_id) DO NOTHING`,
    "sync_seq",
    "profiles",
  ),
  syncSeqGet: owner(
    `SELECT COALESCE((SELECT seq FROM sync_seq WHERE user_id = ?), 0) AS seq`,
    "sync_seq",
  ),
  syncSeqBump: owner(
    `UPDATE sync_seq SET seq = seq + ?1
     WHERE user_id = ?2
       AND (SELECT COALESCE(writes, 0) FROM usage_daily
            WHERE user_id = ?2 AND day = ?3) < ${DAILY_SYNC_POSTS}
     RETURNING seq`,
    "sync_seq",
    "usage_daily",
  ),
  syncPull: owner(
    `SELECT kind, item_id, payload, updated_at, device_id, deleted, seq
     FROM sync_items
     WHERE user_id = ? AND seq > ?
     ORDER BY seq ASC
     LIMIT ?`,
    "sync_items",
  ),
  syncBulkInsert: owner(
    `INSERT INTO sync_items
       (user_id, kind, item_id, payload, updated_at, device_id, deleted, seq)
     SELECT ?1,
            json_extract(j.value, '$.kind'),
            json_extract(j.value, '$.item_id'),
            json_extract(j.value, '$.payload'),
            json_extract(j.value, '$.updated_at'),
            json_extract(j.value, '$.device_id'),
            json_extract(j.value, '$.deleted'),
            (SELECT seq FROM sync_seq WHERE user_id = ?1)
              - ?2 + CAST(j.key AS INTEGER) + 1
     FROM json_each(?3) AS j
     WHERE (SELECT COALESCE(writes, 0) FROM usage_daily
            WHERE user_id = ?1 AND day = ?4) < ${DAILY_SYNC_POSTS}
     ON CONFLICT(user_id, kind, item_id) DO UPDATE SET
       payload = excluded.payload,
       updated_at = excluded.updated_at,
       device_id = excluded.device_id,
       deleted = excluded.deleted,
       seq = excluded.seq
     WHERE excluded.updated_at > sync_items.updated_at
        OR (excluded.updated_at = sync_items.updated_at
            AND excluded.device_id > sync_items.device_id)`,
    "sync_items",
    "usage_daily",
  ),
  syncTrimFavorites: owner(
    `DELETE FROM sync_items
     WHERE user_id = ?1
       AND kind = 'favorites'
       AND item_id NOT IN (
         SELECT item_id FROM sync_items
         WHERE user_id = ?1 AND kind = 'favorites'
         ORDER BY updated_at DESC, item_id DESC
         LIMIT ${SYNC_TRIM_LIMITS.favorites}
       )`,
    "sync_items",
  ),
  syncTrimPlaylists: owner(
    `DELETE FROM sync_items
     WHERE user_id = ?1
       AND kind = 'playlists'
       AND item_id NOT IN (
         SELECT item_id FROM sync_items
         WHERE user_id = ?1 AND kind = 'playlists'
         ORDER BY updated_at DESC, item_id DESC
         LIMIT ${SYNC_TRIM_LIMITS.playlists}
       )`,
    "sync_items",
  ),
  syncTrimHistory: owner(
    `DELETE FROM sync_items
     WHERE user_id = ?1
       AND kind = 'history'
       AND item_id NOT IN (
         SELECT item_id FROM sync_items
         WHERE user_id = ?1 AND kind = 'history'
         ORDER BY updated_at DESC, item_id DESC
         LIMIT ${SYNC_TRIM_LIMITS.history}
       )`,
    "sync_items",
  ),
  syncTombstoneCleanup: maintenance(
    `DELETE FROM sync_items WHERE deleted = 1 AND updated_at < ?`,
    "Tombstones older than 90 days are removed.",
    "sync_items",
  ),
} satisfies Record<string, QueryDef>;
