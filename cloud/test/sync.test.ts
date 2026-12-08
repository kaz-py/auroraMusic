import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";

import { resetDatabase } from "./db";
import {
  api,
  installTestSession,
  registerUser,
  resetSessionAuth,
  signSessionToken,
  type TestKeys,
} from "./helpers";

interface SyncItem {
  kind: string;
  item_id: string;
  payload: unknown;
  updated_at: number;
  device_id: string;
  deleted: boolean;
  seq: number;
}

interface PullBody {
  items: SyncItem[];
  next: number;
  seq: number;
}

interface PushBody {
  accepted: number;
  seq: number;
}

interface ItemOptions {
  kind?: string;
  updated_at?: number;
  device_id?: string;
  deleted?: boolean;
  payload?: unknown;
}

function item(id: string, options: ItemOptions = {}): Record<string, unknown> {
  const result: Record<string, unknown> = {
    kind: options.kind ?? "favorites",
    item_id: id,
    updated_at: options.updated_at ?? 100,
    device_id: options.device_id ?? "device_a",
    deleted: options.deleted ?? false,
  };
  if (options.payload !== undefined) result.payload = options.payload;
  else if (!result.deleted) result.payload = { id };
  return result;
}

async function push(
  token: string,
  items: Array<Record<string, unknown>>,
): Promise<PushBody> {
  const response = await api("/sync", {
    method: "POST",
    token,
    body: { items },
  });
  expect(response.status).toBe(200);
  return (await response.json()) as PushBody;
}

describe("sync", () => {
  let keys: TestKeys;
  let alice: string;
  let bob: string;

  beforeEach(async () => {
    await resetDatabase();
    resetSessionAuth();
    keys = (await installTestSession()).keys;
    alice = await registerUser(keys, "user_alice", "alice");
    bob = await registerUser(keys, "user_bob", "bob");
  });

  it("pushes, pulls and advances the per-user sequence", async () => {
    const result = await push(alice, [
      item("track_1", { updated_at: 100 }),
      item("track_2", { updated_at: 101 }),
    ]);
    expect(result.accepted).toBe(2);
    expect(result.seq).toBe(2);

    const pulled = (await (
      await api("/sync?since=0&limit=10", { token: alice })
    ).json()) as PullBody;
    expect(pulled.items.map((entry) => entry.item_id)).toEqual([
      "track_1",
      "track_2",
    ]);
    expect(pulled.next).toBe(2);
    expect(pulled.seq).toBe(2);

    const empty = (await (
      await api("/sync?since=2", { token: alice })
    ).json()) as PullBody;
    expect(empty.items).toEqual([]);
    expect(empty.next).toBe(2);
    expect(empty.seq).toBe(2);
  });

  it("keeps each user's cursor and rows isolated", async () => {
    await push(alice, [item("track_1")]);
    const bobPull = (await (
      await api("/sync?since=0", { token: bob })
    ).json()) as PullBody;
    expect(bobPull.items).toEqual([]);
    expect(bobPull.seq).toBe(0);
  });

  it("resolves conflicts by updated_at then device_id", async () => {
    await push(alice, [
      item("track_1", { updated_at: 200, payload: { version: "old" } }),
    ]);
    const older = await push(alice, [
      item("track_1", { updated_at: 150, payload: { version: "stale" } }),
    ]);
    expect(older.accepted).toBe(0);

    const newer = await push(alice, [
      item("track_1", { updated_at: 300, payload: { version: "new" } }),
    ]);
    expect(newer.accepted).toBe(1);

    const tieLoss = await push(alice, [
      item("track_1", {
        updated_at: 300,
        device_id: "device_a",
        payload: { version: "tie-lost" },
      }),
    ]);
    expect(tieLoss.accepted).toBe(0);
    const tieWin = await push(alice, [
      item("track_1", {
        updated_at: 300,
        device_id: "device_z",
        payload: { version: "tie-won" },
      }),
    ]);
    expect(tieWin.accepted).toBe(1);

    const pulled = (await (
      await api("/sync?since=0", { token: alice })
    ).json()) as PullBody;
    expect(pulled.items[0]?.payload).toEqual({ version: "tie-won" });
    expect(pulled.items[0]?.device_id).toBe("device_z");
  });

  it("stores tombstones and trims history to the newest 500", async () => {
    await push(alice, [item("gone", { deleted: true, updated_at: 10 })]);
    const tombstone = (await (
      await api("/sync?since=0", { token: alice })
    ).json()) as PullBody;
    expect(tombstone.items[0]?.deleted).toBe(true);
    expect(tombstone.items[0]?.payload).toEqual({});

    for (let batch = 0; batch < 3; batch += 1) {
      const items: Array<Record<string, unknown>> = [];
      const start = batch * 200;
      const end = Math.min(start + 200, 501);
      for (let index = start; index < end; index += 1) {
        items.push(
          item(`history_${index}`, {
            kind: "history",
            updated_at: 1_000 + index,
          }),
        );
      }
      await push(alice, items);
    }
    const count = await env.DB.prepare(
      "SELECT COUNT(*) AS n FROM sync_items WHERE user_id = ? AND kind = 'history'",
    )
      .bind("user_alice")
      .first<{ n: number }>();
    expect(count?.n).toBe(500);
    const oldest = await env.DB.prepare(
      `SELECT item_id FROM sync_items
       WHERE user_id = ? AND kind = 'history'
       ORDER BY updated_at ASC LIMIT 1`,
    )
      .bind("user_alice")
      .first<{ item_id: string }>();
    expect(oldest?.item_id).toBe("history_1");
  });

  it("trims playlists to the newest 300", async () => {
    for (let batch = 0; batch < 2; batch += 1) {
      const items: Array<Record<string, unknown>> = [];
      const start = batch * 200;
      const end = Math.min(start + 200, 301);
      for (let index = start; index < end; index += 1) {
        items.push(
          item(`playlist_${index}`, {
            kind: "playlists",
            updated_at: 2_000 + index,
            payload: { name: `List ${index}` },
          }),
        );
      }
      await push(alice, items);
    }
    const count = await env.DB.prepare(
      "SELECT COUNT(*) AS n FROM sync_items WHERE user_id = ? AND kind = 'playlists'",
    )
      .bind("user_alice")
      .first<{ n: number }>();
    expect(count?.n).toBe(300);
    const oldest = await env.DB.prepare(
      `SELECT item_id FROM sync_items
       WHERE user_id = ? AND kind = 'playlists'
       ORDER BY updated_at ASC LIMIT 1`,
    )
      .bind("user_alice")
      .first<{ item_id: string }>();
    expect(oldest?.item_id).toBe("playlist_1");
  });

  it("validates payload caps, kinds and unknown fields", async () => {
    const tooLargeFavorite = await api("/sync", {
      method: "POST",
      token: alice,
      body: {
        items: [
          item("big", {
            payload: { blob: "x".repeat(5_000) },
          }),
        ],
      },
    });
    expect(tooLargeFavorite.status).toBe(400);

    const unknown = await api("/sync", {
      method: "POST",
      token: alice,
      body: {
        items: [{ ...item("x"), user_id: "user_bob" }],
      },
    });
    expect(unknown.status).toBe(400);

    const badKind = await api("/sync", {
      method: "POST",
      token: alice,
      body: { items: [item("x", { kind: "passwords" })] },
    });
    expect(badKind.status).toBe(400);

    const tooMany = await api("/sync", {
      method: "POST",
      token: alice,
      body: {
        items: Array.from({ length: 201 }, (_, index) => item(`x_${index}`)),
      },
    });
    expect(tooMany.status).toBe(400);
  });

  it("accepts a playlist up to its larger cap", async () => {
    const playlist = {
      kind: "playlists",
      item_id: "playlist_1",
      payload: { name: "Big", tracks: "x".repeat(300_000) },
      updated_at: 100,
      device_id: "device_a",
      deleted: false,
    };
    const body = JSON.stringify({ items: [playlist] });
    const response = await api("/sync", {
      method: "POST",
      token: alice,
      rawBody: body,
    });
    expect(response.status).toBe(200);
    const huge = await api("/sync", {
      method: "POST",
      token: alice,
      rawBody: JSON.stringify({
        items: [
          {
            ...playlist,
            item_id: "playlist_2",
            payload: { name: "Too big", tracks: "x".repeat(600_000) },
          },
        ],
      }),
    });
    expect(huge.status).toBe(413);
  });

  it("enforces the daily sync budget", async () => {
    const day = new Date().toISOString().slice(0, 10);
    await env.DB.prepare(
      `INSERT INTO usage_daily (user_id, day, requests, writes, messages, rooms)
       VALUES (?, ?, 0, 300, 0, 0)
       ON CONFLICT(user_id, day) DO UPDATE SET writes = 300`,
    )
      .bind("user_alice", day)
      .run();
    const response = await api("/sync", {
      method: "POST",
      token: alice,
      body: { items: [item("track_1")] },
    });
    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({ error: "limit", limit: "sync" });
  });
});
