import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";

import { runScheduled } from "../src/cron";
import type { Env } from "../src/env";
import { resetDatabase } from "./db";
import {
  dayKey,
  PRESENCE_TTL_MS,
  SYNC_TOMBSTONE_RETENTION_MS,
  USAGE_RETENTION_DAYS,
} from "../src/limits";

const NOW = Date.UTC(2026, 11, 7, 4, 0, 0);

async function count(sql: string): Promise<number> {
  const row = await env.DB.prepare(sql).first<{ n: number }>();
  return row?.n ?? 0;
}

describe("cron cleanup", () => {
  beforeEach(async () => {
    await resetDatabase();
    await env.DB.batch([
      env.DB.prepare(
        "INSERT INTO profiles (user_id, username, avatar_url, updated_at) VALUES (?, ?, NULL, ?)",
      ).bind("user_a", "alpha", NOW),
      env.DB.prepare(
        "INSERT INTO profiles (user_id, username, avatar_url, updated_at) VALUES (?, ?, NULL, ?)",
      ).bind("user_b", "beta", NOW),
    ]);
  });

  it("deletes expired messages, presence, rooms, tombstones and usage", async () => {
    await env.DB.batch([
      env.DB.prepare(
        `INSERT INTO friend_messages
           (id, from_id, to_id, kind, body, created_at, expires_at)
         VALUES (?, ?, ?, 'text', 'old', ?, ?)`,
      ).bind("expired_message", "user_a", "user_b", NOW - 10_000, NOW - 1),
      env.DB.prepare(
        `INSERT INTO friend_messages
           (id, from_id, to_id, kind, body, created_at, expires_at)
         VALUES (?, ?, ?, 'text', 'new', ?, ?)`,
      ).bind("fresh_message", "user_a", "user_b", NOW, NOW + 60_000),
      env.DB.prepare(
        "INSERT INTO presence (user_id, status, track, updated_at) VALUES (?, 'online', NULL, ?)",
      ).bind("user_a", NOW - PRESENCE_TTL_MS - 1),
      env.DB.prepare(
        "INSERT INTO jam_rooms (code, host_id, created_at, expires_at, max_members) VALUES ('AAAAAA', ?, ?, ?, 15)",
      ).bind("user_a", NOW - 10_000, NOW - 1),
      env.DB.prepare(
        "INSERT INTO jam_members (code, user_id, joined_at) VALUES ('AAAAAA', ?, ?)",
      ).bind("user_a", NOW - 10_000),
      env.DB.prepare(
        `INSERT INTO sync_items
           (user_id, kind, item_id, payload, updated_at, device_id, deleted, seq)
         VALUES (?, 'favorites', 'old', '{}', ?, 'd', 1, 1)`,
      ).bind("user_a", NOW - SYNC_TOMBSTONE_RETENTION_MS - 1),
      env.DB.prepare(
        `INSERT INTO sync_items
           (user_id, kind, item_id, payload, updated_at, device_id, deleted, seq)
         VALUES (?, 'favorites', 'new', '{}', ?, 'd', 1, 2)`,
      ).bind("user_a", NOW),
      env.DB.prepare(
        "INSERT INTO usage_daily (user_id, day, requests, writes, messages, rooms) VALUES (?, ?, 1, 0, 0, 0)",
      ).bind("user_a", dayKey(NOW - (USAGE_RETENTION_DAYS + 1) * 86_400_000)),
      env.DB.prepare(
        "INSERT INTO usage_daily (user_id, day, requests, writes, messages, rooms) VALUES (?, ?, 1, 0, 0, 0)",
      ).bind("user_a", dayKey(NOW)),
    ]);

    await runScheduled({ DB: env.DB } as unknown as Env, NOW);

    expect(
      await count(
        "SELECT COUNT(*) AS n FROM friend_messages WHERE id = 'expired_message'",
      ),
    ).toBe(0);
    expect(
      await count(
        "SELECT COUNT(*) AS n FROM friend_messages WHERE id = 'fresh_message'",
      ),
    ).toBe(1);
    expect(await count("SELECT COUNT(*) AS n FROM presence")).toBe(0);
    expect(await count("SELECT COUNT(*) AS n FROM jam_rooms")).toBe(0);
    expect(await count("SELECT COUNT(*) AS n FROM jam_members")).toBe(0);
    expect(
      await count(
        "SELECT COUNT(*) AS n FROM sync_items WHERE item_id = 'old'",
      ),
    ).toBe(0);
    expect(
      await count(
        "SELECT COUNT(*) AS n FROM sync_items WHERE item_id = 'new'",
      ),
    ).toBe(1);
    expect(
      await count(
        `SELECT COUNT(*) AS n FROM usage_daily WHERE day = '${dayKey(NOW)}'`,
      ),
    ).toBe(1);
    expect(await count("SELECT COUNT(*) AS n FROM usage_daily")).toBe(1);
  });
});
