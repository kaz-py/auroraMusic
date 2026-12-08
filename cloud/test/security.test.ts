import { beforeEach, describe, expect, it } from "vitest";

import {
  api,
  installTestSession,
  resetSessionAuth,
  signSessionToken,
  type TestKeys,
} from "./helpers";
import { resetDatabase } from "./db";

describe("HTTP security defaults", () => {
  let keys: TestKeys;

  beforeEach(async () => {
    await resetDatabase();
    resetSessionAuth();
    keys = (await installTestSession()).keys;
  });

  it("disables CORS and method overrides", async () => {
    const health = await api("/health");
    expect(health.headers.get("Access-Control-Allow-Origin")).toBeNull();
    const preflight = await api("/health", { method: "OPTIONS" });
    expect(preflight.status).toBe(405);
    expect(preflight.headers.get("Access-Control-Allow-Origin")).toBeNull();
  });

  it("rejects missing, malformed and oversized JSON bodies", async () => {
    const token = await signSessionToken(keys, "user_body");
    const wrongType = await api("/me", {
      method: "PUT",
      token,
      rawBody: "not json",
      headers: { "Content-Type": "text/plain" },
    });
    expect(wrongType.status).toBe(415);

    const malformed = await api("/me", {
      method: "PUT",
      token,
      rawBody: "{",
    });
    expect(malformed.status).toBe(400);
    expect(await malformed.json()).toEqual({ error: "invalid_json" });

    const oversized = await api("/me", {
      method: "PUT",
      token,
      rawBody: JSON.stringify({ username: "valid_name", pad: "x".repeat(70 * 1024) }),
    });
    expect(oversized.status).toBe(413);
  });

  it("returns 404 for unknown routes and 405 for wrong methods", async () => {
    const token = await signSessionToken(keys, "user_routes");
    expect((await api("/nope", { token })).status).toBe(404);
    const wrongMethod = await api("/sync", {
      method: "DELETE",
      token,
    });
    expect(wrongMethod.status).toBe(405);
    expect(wrongMethod.headers.get("Allow")).toBe("GET, POST");
  });

  it("does not accept a query token outside the WebSocket route", async () => {
    const token = await signSessionToken(keys, "user_query");
    const response = await api(`/me?token=${encodeURIComponent(token)}`);
    expect(response.status).toBe(401);
  });

  it("requires a profile before any user-owned write", async () => {
    const token = await signSessionToken(keys, "user_no_profile");
    const cases = [
      api("/presence", {
        method: "PUT",
        token,
        body: { status: "online" },
      }),
      api("/messages/user_other", {
        method: "POST",
        token,
        body: { kind: "text", body: "hi" },
      }),
      api("/friends/requests", {
        method: "POST",
        token,
        body: { username: "someone" },
      }),
      api("/friends/requests/request-id/accept", { method: "POST", token }),
      api("/friends/user_other", { method: "DELETE", token }),
      api("/sync", {
        method: "POST",
        token,
        body: {
          items: [
            {
              kind: "favorites",
              item_id: "x",
              payload: {},
              updated_at: 1,
              device_id: "d",
              deleted: false,
            },
          ],
        },
      }),
      api("/jam/rooms", { method: "POST", token }),
    ];
    for (const response of await Promise.all(cases)) {
      expect(response.status).toBe(409);
      expect(await response.json()).toEqual({ error: "profile_required" });
    }
  });

  it("rejects unsafe ids after URL decoding", async () => {
    const token = await signSessionToken(keys, "user_ids");
    const response = await api("/messages/user%2Fbob", { token });
    expect(response.status).toBe(400);
  });
});
