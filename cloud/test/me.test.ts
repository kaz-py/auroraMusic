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

interface Profile {
  user_id: string;
  username: string;
  avatar_url: string | null;
  updated_at: number;
}

describe("profiles", () => {
  let keys: TestKeys;

  beforeEach(async () => {
    await resetDatabase();
    resetSessionAuth();
    keys = (await installTestSession()).keys;
  });

  it("upserts the profile from the JWT and reads it back", async () => {
    const token = await signSessionToken(keys, "user_a");
    const created = await api("/me", {
      method: "PUT",
      token,
      body: { username: "aurora_a", avatar_url: "https://cdn.test/a.png" },
    });
    expect(created.status).toBe(200);
    const profile = (await created.json()) as Profile;
    expect(profile.user_id).toBe("user_a");
    expect(profile.username).toBe("aurora_a");
    expect(profile.avatar_url).toBe("https://cdn.test/a.png");

    const read = await api("/me", { token });
    expect(read.status).toBe(200);
    expect(((await read.json()) as Profile).username).toBe("aurora_a");
  });

  it("validates username, avatar and unknown fields", async () => {
    const token = await signSessionToken(keys, "user_b");
    for (const body of [
      { username: "ab" },
      { username: "UPPER" },
      { username: "bad name" },
      { username: "valid_name", extra: true },
      { username: "valid_name", avatar_url: "http://insecure.test/a.png" },
    ]) {
      const response = await api("/me", { method: "PUT", token, body });
      expect(response.status).toBe(400);
    }
  });

  it("rejects duplicate usernames without leaking the other row", async () => {
    await registerUser(keys, "user_c", "same_name");
    const token = await signSessionToken(keys, "user_d");
    const response = await api("/me", {
      method: "PUT",
      token,
      body: { username: "same_name" },
    });
    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({ error: "username_taken" });
  });

  it("searches by prefix with public fields only", async () => {
    await registerUser(keys, "user_e", "alpha_one");
    await registerUser(keys, "user_f", "alpha_two");
    await registerUser(keys, "user_g", "beta_one");
    const token = await signSessionToken(keys, "user_searcher");
    const response = await api("/users/search?q=alpha", { token });
    expect(response.status).toBe(200);
    const body = (await response.json()) as {
      users: Array<Record<string, unknown>>;
    };
    expect(body.users.map((user) => user.username).sort()).toEqual([
      "alpha_one",
      "alpha_two",
    ]);
    expect(Object.keys(body.users[0] ?? {}).sort()).toEqual([
      "avatar_url",
      "id",
      "username",
    ]);

    const upper = await api("/users/search?q=ALPHA", { token });
    expect(upper.status).toBe(200);
    expect(((await upper.json()) as { users: unknown[] }).users).toHaveLength(2);
  });

  it("requires three characters for a search", async () => {
    const token = await signSessionToken(keys, "user_h");
    expect((await api("/users/search?q=al", { token })).status).toBe(400);
    expect((await api("/users/search", { token })).status).toBe(400);
  });

  it("does not let a user update another profile", async () => {
    await registerUser(keys, "user_i", "owner_name");
    const other = await signSessionToken(keys, "user_j");
    const response = await api("/me", {
      method: "PUT",
      token: other,
      body: { user_id: "user_i", username: "attacker_name" },
    });
    expect(response.status).toBe(400);
    expect(await response.json()).toEqual({
      error: "unknown_field",
      field: "user_id",
    });
    const owner = await signSessionToken(keys, "user_i");
    const read = await api("/me", { token: owner });
    expect(((await read.json()) as Profile).username).toBe("owner_name");
  });
});
