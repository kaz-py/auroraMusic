import { owner, type QueryDef } from "../defs";

export const friendQueries = {
  friendList: owner(
    `SELECT p.user_id AS id, p.username, p.avatar_url,
            pr.status AS presence_status,
            pr.track AS presence_track,
            pr.updated_at AS presence_updated_at
     FROM friend_requests r
     JOIN profiles p
       ON p.user_id = CASE WHEN r.from_id = ? THEN r.to_id ELSE r.from_id END
     LEFT JOIN presence pr
       ON pr.user_id = p.user_id AND pr.updated_at >= ?
     WHERE r.status = 'accepted' AND (r.from_id = ? OR r.to_id = ?)
     ORDER BY p.username`,
    "friend_requests",
    "profiles",
    "presence",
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
