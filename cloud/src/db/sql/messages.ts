import { DAILY_MESSAGES } from "../../limits";
import { checked, maintenance, type QueryDef } from "../defs";

export const messageQueries = {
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
       AND (? = 0 OR created_at < ?)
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
