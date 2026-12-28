import { SQL } from "./sql";
import { changesOf } from "./shared";
import type { JamRoomRow } from "./types";

/**
 * Raw room helpers used only by the JamRoom Durable Object. They are bound to
 * a room code (the capability) and a user id; route handlers use ScopedDb.
 */

export async function loadJamRoom(
  db: D1Database,
  code: string,
): Promise<JamRoomRow | null> {
  return await db.prepare(SQL.jamRoomGet.sql).bind(code).first<JamRoomRow>();
}

export async function countJamMembers(
  db: D1Database,
  code: string,
): Promise<number> {
  const row = await db
    .prepare(SQL.jamMemberCount.sql)
    .bind(code)
    .first<{ n: number }>();
  return row?.n ?? 0;
}

export async function ensureJamMember(
  db: D1Database,
  code: string,
  userId: string,
  now: number,
): Promise<boolean> {
  const result = await db
    .prepare(SQL.jamMemberEnsure.sql)
    .bind(code, userId, now, code, now)
    .run();
  return changesOf(result) > 0;
}

export async function removeJamMember(
  db: D1Database,
  code: string,
  userId: string,
): Promise<void> {
  await db.prepare(SQL.jamMemberDelete.sql).bind(code, userId).run();
}

/** Pushes the expiry forward; false when the room is gone or already expired. */
export async function renewJamRoom(
  db: D1Database,
  code: string,
  hostId: string,
  expiresAt: number,
  now: number,
): Promise<boolean> {
  const result = await db
    .prepare(SQL.jamRoomRenew.sql)
    .bind(expiresAt, code, hostId, now)
    .run();
  return changesOf(result) > 0;
}
