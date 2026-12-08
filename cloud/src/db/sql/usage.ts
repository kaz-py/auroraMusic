import {
  DAILY_MESSAGES,
  DAILY_ROOMS,
  DAILY_SYNC_SNAPSHOTS,
} from "../../limits";
import { owner, type QueryDef } from "../defs";

export const usageQueries = {
  /**
   * One row per user per UTC day. All counters are incremented together, and
   * the conditional WHERE makes an over-limit bump a no-op so the route can
   * detect it from `meta.changes` without an extra read.
   */
  usageBump: owner(
    `INSERT INTO usage_daily (user_id, day, requests, writes, messages, rooms)
     VALUES (?1, ?2, 1, ?3, ?4, ?5)
     ON CONFLICT(user_id, day) DO UPDATE SET
       requests = usage_daily.requests + 1,
       writes = usage_daily.writes + ?3,
       messages = usage_daily.messages + ?4,
       rooms = usage_daily.rooms + ?5
     WHERE (?3 = 0 OR usage_daily.writes < ${DAILY_SYNC_SNAPSHOTS})
       AND (?4 = 0 OR usage_daily.messages < ${DAILY_MESSAGES})
       AND (?5 = 0 OR usage_daily.rooms < ${DAILY_ROOMS})
     RETURNING requests, writes, messages, rooms`,
    "usage_daily",
  ),
} satisfies Record<string, QueryDef>;
