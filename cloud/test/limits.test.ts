import { afterEach, beforeEach, describe, expect, it } from "vitest";

import { setRateLimitersForTests } from "../src/limits";
import {
  api,
  installTestSession,
  resetSessionAuth,
  signSessionToken,
  type TestKeys,
} from "./helpers";
import { fixedLimiter, resetRateLimiters } from "./rate";

describe("rate limiting", () => {
  let keys: TestKeys;

  beforeEach(async () => {
    resetSessionAuth();
    keys = (await installTestSession()).keys;
  });

  afterEach(() => {
    resetRateLimiters();
  });

  it("rejects over the general per-user budget", async () => {
    setRateLimitersForTests({ general: fixedLimiter(false) });
    const token = await signSessionToken(keys, "user_general");
    const response = await api("/me", { token });
    expect(response.status).toBe(429);
    expect(response.headers.get("Retry-After")).toBe("60");
    expect(await response.json()).toEqual({ error: "limit", limit: "general" });
  });

  it("rejects writes over the per-minute budget", async () => {
    setRateLimitersForTests({ write: fixedLimiter(false) });
    const token = await signSessionToken(keys, "user_write");
    const response = await api("/messages/user_other", {
      method: "POST",
      token,
      body: { kind: "text", body: "hi" },
    });
    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({ error: "limit", limit: "write" });
  });

  it("rejects room creation over its budget", async () => {
    setRateLimitersForTests({ rooms: fixedLimiter(false) });
    const token = await signSessionToken(keys, "user_rooms");
    const response = await api("/jam/rooms", { method: "POST", token });
    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({ error: "limit", limit: "rooms" });
  });

  it("throttles repeated unauthenticated failures", async () => {
    setRateLimitersForTests({ unauthenticated: fixedLimiter(false) });
    const response = await api("/me");
    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({
      error: "limit",
      limit: "unauthenticated",
    });
  });
});
