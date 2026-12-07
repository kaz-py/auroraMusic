import { maintenance, owner, type QueryDef } from "../defs";

export const presenceQueries = {
  presenceUpsert: owner(
    `INSERT INTO presence (user_id, status, track, updated_at)
     VALUES (?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET
       status = excluded.status,
       track = excluded.track,
       updated_at = excluded.updated_at`,
    "presence",
  ),
  presenceExpired: maintenance(
    `DELETE FROM presence WHERE updated_at < ?`,
    "Presence expires after its 5-minute TTL.",
    "presence",
  ),
} satisfies Record<string, QueryDef>;
