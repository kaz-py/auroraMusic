import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";

import { resetDatabase } from "./db";
import {
  api,
  installTestSession,
  registerUser,
  resetSessionAuth,
  type TestKeys,
} from "./helpers";

const encoder = new TextEncoder();

function payload(text: string): Uint8Array {
  return encoder.encode(text);
}

async function put(
  token: string,
  version: number,
  bytes: Uint8Array,
  device = "device_a",
): Promise<Response> {
  return await api("/sync/snapshot", {
    method: "PUT",
    token,
    rawBytes: bytes,
    headers: {
      "Content-Type": "application/gzip",
      "If-Match": String(version),
      "X-Device-Id": device,
    },
  });
}

async function bodyOf(response: Response): Promise<string> {
  return new TextDecoder().decode(await response.arrayBuffer());
}

describe("snapshot sync", () => {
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

  it("stores one versioned snapshot and supports ETag revalidation", async () => {
    const empty = await api("/sync/snapshot", { token: alice });
    expect(empty.status).toBe(204);

    const first = await put(alice, 0, payload("snapshot-1"));
    expect(first.status).toBe(200);
    expect(await first.json()).toMatchObject({
      version: 1,
      deviceId: "device_a",
    });

    const read = await api("/sync/snapshot", { token: alice });
    expect(read.status).toBe(200);
    expect(read.headers.get("etag")).toBe('"1"');
    expect(read.headers.get("x-snapshot-version")).toBe("1");
    expect(read.headers.get("x-snapshot-device-id")).toBe("device_a");
    expect(read.headers.get("content-type")).toBe("application/gzip");
    expect(await bodyOf(read)).toBe("snapshot-1");

    const cached = await api("/sync/snapshot", {
      token: alice,
      headers: { "If-None-Match": '"1"' },
    });
    expect(cached.status).toBe(304);
    expect(await cached.text()).toBe("");

    const second = await put(alice, 1, payload("snapshot-2"), "device_b");
    expect(second.status).toBe(200);
    expect(((await second.json()) as { version: number }).version).toBe(2);

    const stale = await put(alice, 1, payload("stale"));
    expect(stale.status).toBe(412);
    expect(await stale.json()).toEqual({
      error: "version_mismatch",
      version: 2,
    });
  });

  it("restores the previous snapshot in one call", async () => {
    await put(alice, 0, payload("good-1"));
    await put(alice, 1, payload("corrupt-2"));
    const restored = await api("/sync/snapshot/restore-previous", {
      method: "POST",
      token: alice,
      headers: { "X-Device-Id": "device_a" },
    });
    expect(restored.status).toBe(200);
    expect(((await restored.json()) as { version: number }).version).toBe(3);

    const read = await api("/sync/snapshot", { token: alice });
    expect(await bodyOf(read)).toBe("good-1");

    const again = await api("/sync/snapshot/restore-previous", {
      method: "POST",
      token: alice,
    });
    expect(again.status).toBe(200);
    const readAgain = await api("/sync/snapshot", { token: alice });
    expect(await bodyOf(readAgain)).toBe("corrupt-2");
  });

  it("rejects oversized bodies and the wrong media type", async () => {
    const tooBig = new Uint8Array(1024 * 1024 + 1);
    const response = await put(alice, 0, tooBig);
    expect(response.status).toBe(413);

    const wrongType = await api("/sync/snapshot", {
      method: "PUT",
      token: alice,
      rawBody: "not gzip",
      headers: { "If-Match": "0", "Content-Type": "text/plain" },
    });
    expect(wrongType.status).toBe(415);

    const missingMatch = await api("/sync/snapshot", {
      method: "PUT",
      token: alice,
      rawBytes: payload("data"),
      headers: { "Content-Type": "application/gzip" },
    });
    expect(missingMatch.status).toBe(400);
  });

  it("accepts the first snapshot of a day that has no usage row yet", async () => {
    await env.DB.prepare("DELETE FROM usage_daily").run();
    const response = await put(alice, 0, payload("data"));
    expect(response.status).toBe(200);
  });

  it("enforces the daily snapshot write budget", async () => {
    const day = new Date().toISOString().slice(0, 10);
    await env.DB.prepare(
      `INSERT INTO usage_daily (user_id, day, requests, writes, messages, rooms)
       VALUES (?, ?, 0, 20, 0, 0)
       ON CONFLICT(user_id, day) DO UPDATE SET writes = 20`,
    )
      .bind("user_alice", day)
      .run();
    const response = await put(alice, 0, payload("data"));
    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({ error: "limit", limit: "sync" });
  });

  it("isolates user A and user B snapshots", async () => {
    await put(alice, 0, payload("alice-data"));
    const bobRead = await api("/sync/snapshot", { token: bob });
    expect(bobRead.status).toBe(204);

    const bobWrite = await put(bob, 0, payload("bob-data"));
    expect(bobWrite.status).toBe(200);
    expect(((await bobWrite.json()) as { version: number }).version).toBe(1);

    const aliceRead = await api("/sync/snapshot", { token: alice });
    expect(await bodyOf(aliceRead)).toBe("alice-data");
  });

  it("removed the old per-item endpoints", async () => {
    expect((await api("/sync", { token: alice })).status).toBe(404);
    const wrongMethod = await api("/sync/snapshot", {
      method: "DELETE",
      token: alice,
    });
    expect(wrongMethod.status).toBe(405);
    expect(wrongMethod.headers.get("Allow")).toBe("GET, PUT");
  });
});
