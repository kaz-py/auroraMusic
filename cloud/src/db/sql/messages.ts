import { DAILY_MESSAGES } from "../../limits";
import { checked, maintenance, owner, type QueryDef } from "../defs";

function inboxBranch(side: "from_id" | "to_id"): string {
  return `SELECT * FROM (
    SELECT m.id, m.from_id, m.to_id, m.kind, m.body, m.created_at, m.expires_at
    FROM friend_messages m
    WHERE m.${side} = ?1 AND m.expires_at > ?2
      AND EXISTS (
        SELECT 1 FROM friend_requests f WHERE f.status = 'accepted'
          AND min(f.from_id, f.to_id) = min(m.from_id, m.to_id)
          AND max(f.from_id, f.to_id) = max(m.from_id, m.to_id)
      )
    ORDER BY m.created_at DESC, m.id DESC LIMIT ?3
  )`;
}

export const messageQueries = {
  messageRecent: owner(
    `${inboxBranch("from_id")} UNION ALL ${inboxBranch("to_id")}
     ORDER BY created_at DESC, id DESC LIMIT ?3`,
    "friend_messages",
    "friend_requests",
  ),
  messageList: checked(
    `SELECT id, from_id, to_id, kind, body, created_at, expires_at
     FROM friend_messages
     WHERE ((from_id = ? AND to_id = ?) OR (from_id = ? AND to_id = ?))
       AND EXISTS (
         SELECT 1 FROM friend_requests
         WHERE status = 'accepted'
           AND ((from_id = ? AND to_id = ?) OR (from_id = ? AND to_id = ?))
       )
       AND expires_at > ?
       AND (? = 0 OR created_at < ? OR (created_at = ? AND id < ?))
     ORDER BY created_at DESC, id DESC
     LIMIT ?`,
    ["areFriends"],
    "friend_messages",
    "friend_requests",
  ),
  messageInsert: checked(
    `INSERT INTO friend_messages
       (id, from_id, to_id, kind, body, created_at, expires_at)
     SELECT ?, ?, ?, ?, ?, ?, ?
     WHERE EXISTS (
       SELECT 1 FROM friend_requests
       WHERE status = 'accepted'
         AND ((from_id = ? AND to_id = ?) OR (from_id = ? AND to_id = ?))
     )
     AND COALESCE((SELECT messages FROM usage_daily
          WHERE user_id = ? AND day = ?), 0) < ${DAILY_MESSAGES}`,
    ["areFriends"],
    "friend_messages",
    "friend_requests",
    "usage_daily",
  ),
  messageExpired: maintenance(
    `DELETE FROM friend_messages WHERE expires_at <= ?`,
    "Messages have a 30-day TTL; Jam invites last 2 hours.",
    "friend_messages",
  ),
} satisfies Record<string, QueryDef>;
