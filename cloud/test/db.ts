import { env } from "cloudflare:test";

/**
 * Clears every table between tests. D1 storage is shared per worker file in
 * this integration, so each test starts from a clean, migrated database.
 */
export async function resetDatabase(): Promise<void> {
  await env.DB.batch([
    env.DB.prepare("DELETE FROM sessions"),
    env.DB.prepare("DELETE FROM jam_members"),
    env.DB.prepare("DELETE FROM jam_rooms"),
    env.DB.prepare("DELETE FROM usage_daily"),
    env.DB.prepare("DELETE FROM sync_items"),
    env.DB.prepare("DELETE FROM sync_seq"),
    env.DB.prepare("DELETE FROM presence"),
    env.DB.prepare("DELETE FROM friend_messages"),
    env.DB.prepare("DELETE FROM friend_requests"),
    env.DB.prepare("DELETE FROM profiles"),
  ]);
}
