import { owner, publicRead, type QueryDef } from "../defs";

export const profileQueries = {
  profileGet: owner(
    `SELECT user_id, username, avatar_url, updated_at
     FROM profiles
     WHERE user_id = ?`,
    "profiles",
  ),
  profileExists: owner(
    `SELECT 1 AS ok FROM profiles WHERE user_id = ?`,
    "profiles",
  ),
  profilePublicByUsername: publicRead(
    `SELECT user_id, username, avatar_url
     FROM profiles
     WHERE username = ?`,
    "profiles",
  ),
  profileSearch: publicRead(
    `SELECT user_id AS id, username, avatar_url
     FROM profiles
     WHERE username LIKE ? ESCAPE '\\' AND user_id <> ?
     ORDER BY username
     LIMIT ?`,
    "profiles",
  ),
  profileUpsert: owner(
    `INSERT INTO profiles (user_id, username, avatar_url, updated_at)
     VALUES (?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET
       username = excluded.username,
       avatar_url = excluded.avatar_url,
       updated_at = excluded.updated_at`,
    "profiles",
  ),
} satisfies Record<string, QueryDef>;
