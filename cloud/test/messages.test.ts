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

interface Message {
  id: string;
  from_id: string;
  to_id: string;
  kind: string;
  body: string;
  created_at: number;
  expires_at: number;
}

async function becomeFriends(keys: TestKeys): Promise<void> {
  const alice = await signSessionToken(keys, "user_alice");
  const bob = await signSessionToken(keys, "user_bob");
  const request = await api("/friends/requests", {
    method: "POST",
    token: alice,
    body: { username: "bob" },
  });
  const id = ((await request.json()) as { id: string }).id;
  await api(`/friends/requests/${id}/accept`, { method: "POST", token: bob });
}

function wait(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

describe("friend messages", () => {
  let keys: TestKeys;
  let alice: string;
  let bob: string;
  let carol: string;

  beforeEach(async () => {
    await resetDatabase();
    resetSessionAuth();
    keys = (await installTestSession()).keys;
    alice = await registerUser(keys, "user_alice", "alice");
    bob = await registerUser(keys, "user_bob", "bob");
    carol = await registerUser(keys, "user_carol", "carol");
    await becomeFriends(keys);
  });

  it("limits the inbox to live friends and pages tied timestamps", async () => {
    const now = Date.now();
    for (const [id, from, to, expiry] of [
      ["message_a", "user_bob", "user_alice", now + 60000],
      ["message_b", "user_alice", "user_bob", now + 60000],
      ["message_c", "user_bob", "user_alice", now - 1],
      ["message_d", "user_carol", "user_alice", now + 60000],
    ]) {
      await env.DB.prepare(`INSERT INTO friend_messages
        (id,from_id,to_id,kind,body,created_at,expires_at) VALUES (?,?,?,'text','hi',?,?)`)
        .bind(id, from, to, id === "message_c" ? now - 1000 : now, expiry).run();
    }
    const ids = async (url: string, token: string) => {
      const response = await api(url, { token });
      expect(response.status).toBe(200);
      const body = await response.json<{ messages: Message[] }>();
      return body.messages.map(m => m.id);
    };
    expect(await ids("/messages", alice)).toEqual(["message_b", "message_a"]);
    expect(await ids("/messages?userId=user_alice", carol)).toEqual([]);
    expect(await ids(`/messages/user_bob?before=${now}&beforeId=message_b`, alice)).toEqual(["message_a"]);
    expect(await ids(`/messages/user_bob?before=${now}`, alice)).toEqual([]);
  });

  it("sends and pages messages between friends", async () => {
    const first = await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      body: { kind: "text", body: "hello" },
    });
    expect(first.status).toBe(201);
    await wait(5);
    const second = await api("/messages/user_alice", {
      method: "POST",
      token: bob,
      body: { kind: "text", body: "hi back" },
    });
    expect(second.status).toBe(201);

    const list = await api("/messages/user_bob", { token: alice });
    expect(list.status).toBe(200);
    const body = (await list.json()) as { messages: Message[] };
    expect(body.messages.map((message) => message.body)).toEqual([
      "hi back",
      "hello",
    ]);

    const before = body.messages[0]?.created_at as number;
    const page = await api(`/messages/user_bob?before=${before}&limit=1`, {
      token: alice,
    });
    const older = (await page.json()) as { messages: Message[] };
    expect(older.messages).toHaveLength(1);
    expect(older.messages[0]?.body).toBe("hello");
  });

  it("keeps conversations private", async () => {
    await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      body: { kind: "text", body: "secret" },
    });
    const outsider = await api("/messages/user_alice", { token: carol });
    expect(outsider.status).toBe(403);
    expect(await outsider.json()).toEqual({ error: "not_friends" });

    const spoof = await api("/messages/user_bob", {
      method: "POST",
      token: carol,
      body: { kind: "text", body: "spoof" },
    });
    expect(spoof.status).toBe(403);
  });

  it("stops access as soon as the friendship is removed", async () => {
    await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      body: { kind: "text", body: "before unfriend" },
    });
    await api("/friends/user_bob", { method: "DELETE", token: alice });
    const afterRead = await api("/messages/user_bob", { token: bob });
    expect(afterRead.status).toBe(403);
    const afterWrite = await api("/messages/user_alice", {
      method: "POST",
      token: bob,
      body: { kind: "text", body: "after unfriend" },
    });
    expect(afterWrite.status).toBe(403);
  });

  it("applies the 30-day TTL and the 2-hour Jam invite TTL", async () => {
    const now = Date.now();
    await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      body: { kind: "text", body: "text" },
    });
    await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      body: { kind: "jam", body: "ABCDEF" },
    });
    const rows = await env.DB.prepare(
      `SELECT kind, expires_at, created_at FROM friend_messages
       WHERE from_id = ? ORDER BY created_at`,
    )
      .bind("user_alice")
      .all<{ kind: string; expires_at: number; created_at: number }>();
    const text = rows.results.find((row) => row.kind === "text");
    const jam = rows.results.find((row) => row.kind === "jam");
    expect((text?.expires_at ?? 0) - (text?.created_at ?? 0)).toBe(
      30 * 24 * 60 * 60_000,
    );
    expect((jam?.expires_at ?? 0) - (jam?.created_at ?? 0)).toBe(2 * 60 * 60_000);
    expect(Math.abs((text?.created_at ?? 0) - now)).toBeLessThan(5_000);
  });

  it("rejects unknown fields and malformed bodies", async () => {
    for (const payload of [
      { kind: "text", body: "hello", to_id: "user_bob" },
      { kind: "voice", body: "hello" },
      { kind: "jam", body: "abc" },
      { kind: "jam", body: "ABCDE0" },
      { kind: "text" },
    ]) {
      const response = await api("/messages/user_bob", {
        method: "POST",
        token: alice,
        body: payload,
      });
      expect(response.status).toBe(400);
    }
    const tooLarge = await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      rawBody: JSON.stringify({ kind: "text", body: "x".repeat(70 * 1024) }),
    });
    expect(tooLarge.status).toBe(413);
  });

  it("accepts the first message of a day that has no usage row yet", async () => {
    await env.DB.prepare("DELETE FROM usage_daily").run();
    const response = await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      body: { kind: "text", body: "first of the day" },
    });
    expect(response.status).toBe(201);
  });

  it("enforces the daily message budget", async () => {
    const day = new Date().toISOString().slice(0, 10);
    await env.DB.prepare(
      `INSERT INTO usage_daily (user_id, day, requests, writes, messages, rooms)
       VALUES (?, ?, 0, 0, 200, 0)
       ON CONFLICT(user_id, day) DO UPDATE SET messages = 200`,
    )
      .bind("user_alice", day)
      .run();
    const response = await api("/messages/user_bob", {
      method: "POST",
      token: alice,
      body: { kind: "text", body: "one too many" },
    });
    expect(response.status).toBe(429);
    expect(response.headers.get("Retry-After")).toBeTruthy();
    expect(await response.json()).toEqual({
      error: "limit",
      limit: "messages",
    });
  });
});
