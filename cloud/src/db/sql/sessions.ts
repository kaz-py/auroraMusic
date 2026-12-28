import { checked, maintenance, owner, type QueryDef } from "../defs";

/**
 * Refresh sessions. Tokens never appear in SQL: only their SHA-256 hash is
 * stored, and rotation keeps the previous row as a replay detector.
 */
export const sessionQueries = {
  sessionByHash: checked(
    `SELECT id, user_id, token_hash, device_label, created_at, expires_at,
            rotated_from, rotated_at
     FROM sessions
     WHERE token_hash = ?`,
    ["sessionToken"],
    "sessions",
  ),
  sessionInsert: owner(
    `INSERT INTO sessions
       (id, user_id, token_hash, device_label, created_at, expires_at, rotated_from, rotated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, NULL)`,
    "sessions",
  ),
  sessionRotateMark: owner(
    `UPDATE sessions SET rotated_at = ?
     WHERE id = ? AND user_id = ? AND rotated_at IS NULL`,
    "sessions",
  ),
  sessionDeleteById: owner(
    `DELETE FROM sessions WHERE id = ? AND user_id = ?`,
    "sessions",
  ),
  sessionDeleteByHash: checked(
    `DELETE FROM sessions WHERE token_hash = ?`,
    ["sessionToken"],
    "sessions",
  ),
  sessionDeleteAll: owner(
    `DELETE FROM sessions WHERE user_id = ?`,
    "sessions",
  ),
  sessionTrim: owner(
    `DELETE FROM sessions
     WHERE user_id = ?1 AND rotated_at IS NULL
       AND id NOT IN (
         SELECT id FROM sessions
         WHERE user_id = ?1 AND rotated_at IS NULL
         ORDER BY created_at DESC, id DESC
         LIMIT 10
       )`,
    "sessions",
  ),
  sessionExpired: maintenance(
    `DELETE FROM sessions WHERE expires_at < ?`,
    "Refresh sessions expire after 90 days.",
    "sessions",
  ),
} satisfies Record<string, QueryDef>;
