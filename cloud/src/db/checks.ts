import type { CheckName } from "./defs";
import type { TableName } from "./policies";

/**
 * Named isolation checks. These are the only predicates allowed to widen a
 * query beyond `user_id = ?`; each is a small, parameterized statement.
 */
export interface CheckDef {
  readonly sql: string;
  readonly description: string;
  readonly tables: readonly TableName[];
}

export const CHECKS: Record<CheckName, CheckDef> = {
  areFriends: {
    sql: `SELECT 1 AS ok FROM friend_requests
          WHERE status = 'accepted'
            AND ((from_id = ? AND to_id = ?) OR (from_id = ? AND to_id = ?))
          LIMIT 1`,
    description: "An accepted friend_requests row links both users.",
    tables: ["friend_requests"],
  },
  jamCode: {
    sql: `SELECT 1 AS ok FROM jam_rooms
          WHERE code = ? AND expires_at > ?
          LIMIT 1`,
    description: "The random room code is the capability to access a Jam room.",
    tables: ["jam_rooms"],
  },
  roomMember: {
    sql: `SELECT 1 AS ok FROM jam_members
          WHERE code = ? AND user_id = ?
          LIMIT 1`,
    description: "The user joined this room code.",
    tables: ["jam_members"],
  },
  sessionToken: {
    sql: `SELECT 1 AS ok FROM sessions WHERE token_hash = ? LIMIT 1`,
    description: "The opaque refresh token matches a stored SHA-256 hash.",
    tables: ["sessions"],
  },
};

export async function areFriends(
  db: D1Database,
  userId: string,
  otherId: string,
): Promise<boolean> {
  const row = await db
    .prepare(CHECKS.areFriends.sql)
    .bind(userId, otherId, otherId, userId)
    .first<{ ok: number }>();
  return row !== null;
}

export async function isRoomMember(
  db: D1Database,
  code: string,
  userId: string,
): Promise<boolean> {
  const row = await db
    .prepare(CHECKS.roomMember.sql)
    .bind(code, userId)
    .first<{ ok: number }>();
  return row !== null;
}
