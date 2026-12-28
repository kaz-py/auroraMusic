import { MAX_PENDING_REQUESTS } from "../../limits";
import { owner, type QueryDef } from "../defs";

export const friendQueries = {
  friendList: owner(
    `SELECT p.user_id AS id, p.username, p.avatar_url
     FROM friend_requests r
     JOIN profiles p
       ON p.user_id = CASE WHEN r.from_id = ? THEN r.to_id ELSE r.from_id END
     WHERE r.status = 'accepted' AND (r.from_id = ? OR r.to_id = ?)
     ORDER BY p.username`,
    "friend_requests",
    "profiles",
  ),
  friendRequestPending: owner(
    `SELECT r.id, r.from_id, r.to_id, r.status, r.created_at,
            p.user_id AS other_id, p.username AS other_username,
            p.avatar_url AS other_avatar_url
     FROM friend_requests r
     JOIN profiles p
       ON p.user_id = CASE WHEN r.from_id = ? THEN r.to_id ELSE r.from_id END
     WHERE r.status = 'pending' AND (r.from_id = ? OR r.to_id = ?)
     ORDER BY r.created_at DESC, r.id DESC
     LIMIT ${MAX_PENDING_REQUESTS}`,
    "friend_requests",
    "profiles",
  ),
  friendRequestClearDeclined: owner(
    `DELETE FROM friend_requests
     WHERE status = 'declined' AND from_id = ? AND to_id = ?`,
    "friend_requests",
  ),
  friendRequestInsert: owner(
    `INSERT INTO friend_requests (id, from_id, to_id, status, created_at)
     VALUES (?, ?, ?, 'pending', ?)`,
    "friend_requests",
  ),
  friendRequestRespond: owner(
    `UPDATE friend_requests SET status = ?
     WHERE id = ? AND to_id = ? AND status = 'pending'`,
    "friend_requests",
  ),
  friendRequestDelete: owner(
    `DELETE FROM friend_requests
     WHERE id = ? AND (from_id = ? OR to_id = ?)`,
    "friend_requests",
  ),
  friendshipDelete: owner(
    `DELETE FROM friend_requests
     WHERE status = 'accepted'
       AND ((from_id = ? AND to_id = ?) OR (from_id = ? AND to_id = ?))`,
    "friend_requests",
  ),
} satisfies Record<string, QueryDef>;
