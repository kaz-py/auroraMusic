import { DAILY_ROOMS, MAX_JAM_MEMBERS, ROOMS_PER_HOUR } from "../../limits";
import { checked, maintenance, owner, type QueryDef } from "../defs";

export const jamQueries = {
  jamRoomGet: checked(
    `SELECT code, host_id, created_at, expires_at, max_members
     FROM jam_rooms
     WHERE code = ?
     LIMIT 1`,
    ["jamCode"],
    "jam_rooms",
  ),
  jamRecentRoomCount: owner(
    `SELECT COUNT(*) AS n FROM jam_rooms
     WHERE host_id = ? AND created_at > ?`,
    "jam_rooms",
  ),
  jamRoomCreate: owner(
    `INSERT INTO jam_rooms (code, host_id, created_at, expires_at, max_members)
     SELECT ?, ?, ?, ?, ?
     WHERE (SELECT COUNT(*) FROM jam_rooms
            WHERE host_id = ? AND created_at > ?) < ${ROOMS_PER_HOUR}
       AND COALESCE((SELECT rooms FROM usage_daily
            WHERE user_id = ? AND day = ?), 0) < ${DAILY_ROOMS}`,
    "jam_rooms",
    "usage_daily",
  ),
  jamMemberEnsure: checked(
    `INSERT INTO jam_members (code, user_id, joined_at)
     SELECT ?, ?, ?
     WHERE EXISTS (
       SELECT 1 FROM jam_rooms WHERE code = ? AND expires_at > ?
     )
     ON CONFLICT(code, user_id) DO NOTHING`,
    ["jamCode"],
    "jam_members",
    "jam_rooms",
  ),
  jamMemberExists: owner(
    `SELECT 1 AS ok FROM jam_members WHERE code = ? AND user_id = ?`,
    "jam_members",
  ),
  jamMemberCount: checked(
    `SELECT COUNT(*) AS n FROM jam_members WHERE code = ?`,
    ["jamCode"],
    "jam_members",
  ),
  jamMemberDelete: owner(
    `DELETE FROM jam_members WHERE code = ? AND user_id = ?`,
    "jam_members",
  ),
  jamRoomDelete: owner(
    `DELETE FROM jam_rooms WHERE code = ? AND host_id = ?`,
    "jam_rooms",
  ),
  jamRoomTransfer: owner(
    `UPDATE jam_rooms SET host_id = ?1
     WHERE code = ?2 AND host_id = ?3 AND expires_at > ?4
       AND EXISTS (SELECT 1 FROM jam_members WHERE code = ?2 AND user_id = ?1)`,
    "jam_rooms", "jam_members",
  ),
  jamRoomRenew: owner(
    `UPDATE jam_rooms SET expires_at = ?
     WHERE code = ? AND host_id = ? AND expires_at > ?`,
    "jam_rooms",
  ),
  jamRoomExpired: maintenance(
    `DELETE FROM jam_rooms WHERE expires_at <= ?`,
    "Jam rooms expire 2 hours after the host was last connected.",
    "jam_rooms",
  ),
} satisfies Record<string, QueryDef>;
