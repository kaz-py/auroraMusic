import { DAILY_SYNC_SNAPSHOTS } from "../../limits";
import { owner, type QueryDef } from "../defs";

export const syncQueries = {
  syncSnapshotMeta: owner(
    `SELECT version, updated_at, device_id, size
     FROM sync_snapshots
     WHERE user_id = ?`,
    "sync_snapshots",
  ),
  syncSnapshotData: owner(
    `SELECT version, data, updated_at, device_id, size
     FROM sync_snapshots
     WHERE user_id = ?`,
    "sync_snapshots",
  ),
  syncSnapshotInsert: owner(
    `INSERT INTO sync_snapshots
       (user_id, version, data, size, updated_at, device_id,
        prev_version, prev_data, prev_updated_at)
     SELECT ?1, 1, ?2, ?3, ?4, ?5, NULL, NULL, NULL
     WHERE ?6 = 0
       AND COALESCE((SELECT writes FROM usage_daily
            WHERE user_id = ?1 AND day = ?7), 0) < ${DAILY_SYNC_SNAPSHOTS}
     ON CONFLICT(user_id) DO UPDATE SET
       prev_version = sync_snapshots.version,
       prev_data = sync_snapshots.data,
       prev_updated_at = sync_snapshots.updated_at,
       version = sync_snapshots.version + 1,
       data = excluded.data,
       size = excluded.size,
       updated_at = excluded.updated_at,
       device_id = excluded.device_id
     WHERE sync_snapshots.version = ?6
       AND COALESCE((SELECT writes FROM usage_daily
            WHERE user_id = ?1 AND day = ?7), 0) < ${DAILY_SYNC_SNAPSHOTS}
     RETURNING version`,
    "sync_snapshots",
    "usage_daily",
  ),
  syncSnapshotUpdate: owner(
    `UPDATE sync_snapshots
     SET prev_version = version,
         prev_data = data,
         prev_updated_at = updated_at,
         version = version + 1,
         data = ?2,
         size = ?3,
         updated_at = ?4,
         device_id = ?5
     WHERE user_id = ?1
       AND version = ?6
       AND COALESCE((SELECT writes FROM usage_daily
            WHERE user_id = ?1 AND day = ?7), 0) < ${DAILY_SYNC_SNAPSHOTS}
     RETURNING version`,
    "sync_snapshots",
    "usage_daily",
  ),
  syncSnapshotRestore: owner(
    `UPDATE sync_snapshots
     SET prev_version = version,
         prev_data = data,
         prev_updated_at = updated_at,
         version = version + 1,
         data = prev_data,
         size = length(prev_data),
         updated_at = ?2,
         device_id = ?3
     WHERE user_id = ?1
       AND prev_data IS NOT NULL
       AND COALESCE((SELECT writes FROM usage_daily
            WHERE user_id = ?1 AND day = ?4), 0) < ${DAILY_SYNC_SNAPSHOTS}
     RETURNING version`,
    "sync_snapshots",
    "usage_daily",
  ),
} satisfies Record<string, QueryDef>;
