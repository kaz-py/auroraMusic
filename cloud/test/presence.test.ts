import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";

import { PRESENCE_TTL_MS } from "../src/limits";
import { resetDatabase } from "./db";
import {
  api,
  installTestSession,
  registerUser,
  resetSessionAuth,
  signSessionToken,
  type TestKeys,
} from "./helpers";

interface FriendList {
  friends: Array<{
    id: string;
    presence: { status: string; track: unknown } | null;
  }>;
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

describe("presence", () => {
  let keys: TestKeys;
  let alice: string;
  let bob: string;

  beforeEach(async () => {
    await resetDatabase();
    resetSessionAuth();
    keys = (await installTestSession()).keys;
    alice = await registerUser(keys, "user_alice", "alice");
    bob = await registerUser(keys, "user_bob", "bob");
    await becomeFriends(keys);
  });

  it("validates status and track fields", async () => {
    for (const body of [
      { status: "invisible" },
      { status: "online", track: { title: "", artist: "A" } },
      { status: "online", track: { title: "T", artist: "A", album: "X" } },
      { status: "online", track: {} },
    ]) {
      const response = await api("/presence", {
        method: "PUT",
        token: bob,
        body,
      });
      expect(response.status).toBe(400);
    }
  });

  it("requires a profile before storing presence", async () => {
    const stranger = await signSessionToken(keys, "user_stranger");
    const response = await api("/presence", {
      method: "PUT",
      token: stranger,
      body: { status: "online" },
    });
    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({ error: "profile_required" });
  });

  it("is visible to friends only and expires after five minutes", async () => {
    const updated = await api("/presence", {
      method: "PUT",
      token: bob,
      body: { status: "busy" },
    });
    expect(updated.status).toBe(200);

    const visible = (await (
      await api("/friends", { token: alice })
    ).json()) as FriendList;
    expect(visible.friends[0]?.presence?.status).toBe("busy");

    await env.DB.prepare(
      "UPDATE presence SET updated_at = ? WHERE user_id = ?",
    )
      .bind(Date.now() - PRESENCE_TTL_MS - 1_000, "user_bob")
      .run();
    const expired = (await (
      await api("/friends", { token: alice })
    ).json()) as FriendList;
    expect(expired.friends[0]?.presence).toBeNull();
  });

  it("only writes the caller's presence", async () => {
    await api("/presence", {
      method: "PUT",
      token: bob,
      body: { status: "online" },
    });
    await api("/presence", {
      method: "PUT",
      token: alice,
      body: { status: "busy" },
    });
    const rows = await env.DB.prepare(
      "SELECT user_id, status FROM presence ORDER BY user_id",
    ).all<{ user_id: string; status: string }>();
    expect(rows.results).toEqual([
      { user_id: "user_alice", status: "busy" },
      { user_id: "user_bob", status: "online" },
    ]);
  });
});
