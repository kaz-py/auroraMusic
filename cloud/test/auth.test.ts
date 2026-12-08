import { beforeEach, describe, expect, it } from "vitest";
import { env } from "cloudflare:test";

import {
  requireDiscordClientId,
  setDiscordFetcherForTests,
} from "../src/auth/discord";
import { HttpError } from "../src/http";
import { resetDatabase } from "./db";
import {
  api,
  installTestSession,
  resetSessionAuth,
  signSessionToken,
  TEST_ISSUER,
  type TestKeys,
} from "./helpers";

interface SessionBody {
  access_token: string;
  refresh_token: string;
  token_type: string;
  expires_in: number;
  user: { id: string; username: string; avatar_url: string | null };
}

const APP_ID = "123456789012345678";

function fakeDiscord(
  user: {
    id?: string;
    username?: string;
    global_name?: string | null;
    avatar?: string | null;
  } = {},
  token = "discord-access-token",
  options: {
    applicationId?: string;
    scopes?: string[];
    expires?: string | number | null;
  } = {},
): void {
  setDiscordFetcherForTests(async (baseUrl, accessToken) => {
    expect(baseUrl).toBe("https://discord.test/api");
    if (accessToken !== token) throw new HttpError(401, "unauthorized");
    return {
      application: { id: options.applicationId ?? APP_ID },
      scopes: options.scopes ?? ["identify"],
      expires:
        options.expires === undefined
          ? new Date(Date.now() + 60 * 60_000).toISOString()
          : options.expires,
      user: {
        id: user.id ?? "123456789012345678",
        username: user.username ?? "old_name",
        global_name:
          user.global_name === undefined ? "Nueva Persona" : user.global_name,
        avatar: user.avatar === undefined ? "abcdef012345" : user.avatar,
      },
    };
  });
}

async function login(
  body: Record<string, unknown> = {
    access_token: "discord-access-token",
    device_label: "linux",
  },
): Promise<SessionBody> {
  const response = await api("/v1/auth/discord", { method: "POST", body });
  expect(response.status).toBe(200);
  return (await response.json()) as SessionBody;
}

async function refresh(refreshToken: string): Promise<Response> {
  return await api("/v1/auth/refresh", {
    method: "POST",
    body: { refresh_token: refreshToken },
  });
}

describe("Aurora session authentication", () => {
  let keys: TestKeys;

  beforeEach(async () => {
    await resetDatabase();
    resetSessionAuth();
    keys = (await installTestSession()).keys;
  });

  it("accepts a valid access token", async () => {
    const token = await signSessionToken(keys, "discord:user_valid");
    const response = await api("/me", { token });
    expect(response.status).toBe(404);
    expect(await response.json()).toEqual({ error: "profile_required" });
  });

  it("rejects a missing token", async () => {
    const response = await api("/me");
    expect(response.status).toBe(401);
    expect(await response.json()).toEqual({ error: "unauthorized" });
  });

  it("rejects an expired token", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await signSessionToken(keys, "user_expired", {
      exp: now - 120,
    });
    expect((await api("/me", { token })).status).toBe(401);
  });

  it("rejects a token from another issuer", async () => {
    const token = await signSessionToken(keys, "user_iss", {
      iss: "https://eve.test",
    });
    expect((await api("/me", { token })).status).toBe(401);
  });

  it("rejects alg none and unsupported algorithms", async () => {
    const none = await signSessionToken(keys, "user_none", { alg: "none" });
    expect((await api("/me", { token: none })).status).toBe(401);
    const rs = await signSessionToken(keys, "user_rs", { alg: "RS256" });
    expect((await api("/me", { token: rs })).status).toBe(401);
  });

  it("rejects a bad signature", async () => {
    const token = await signSessionToken(keys, "user_bad_sig");
    const [header, payload, signature] = token.split(".") as [
      string,
      string,
      string,
    ];
    const changed = `${payload.startsWith("e") ? "f" : "e"}${payload.slice(1)}`;
    expect((await api("/me", { token: `${header}.${changed}.${signature}` })).status).toBe(
      401,
    );
  });

  it("rejects the wrong header or payload type", async () => {
    const headerTyp = await signSessionToken(keys, "user_header_typ", {
      headerTyp: "JWT",
    });
    expect((await api("/me", { token: headerTyp })).status).toBe(401);
    const claimTyp = await signSessionToken(keys, "user_claim_typ", {
      typ: "id_token",
    });
    expect((await api("/me", { token: claimTyp })).status).toBe(401);
  });

  it("rejects a token that is not valid yet", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await signSessionToken(keys, "user_nbf", {
      nbf: now + 120,
    });
    expect((await api("/me", { token })).status).toBe(401);
  });

  it("signs in with Discord, upserts the profile and returns a session", async () => {
    fakeDiscord();
    const session = await login();
    expect(session.token_type).toBe("Bearer");
    expect(session.expires_in).toBe(3600);
    expect(session.user).toEqual({
      id: "discord:123456789012345678",
      username: "nueva_persona",
      avatar_url:
        "https://cdn.discordapp.com/avatars/123456789012345678/abcdef012345.png?size=128",
    });

    const profile = await api("/me", { token: session.access_token });
    expect(profile.status).toBe(200);
    expect(await profile.json()).toEqual({
      user_id: "discord:123456789012345678",
      username: "nueva_persona",
      avatar_url:
        "https://cdn.discordapp.com/avatars/123456789012345678/abcdef012345.png?size=128",
      updated_at: expect.any(Number),
    });
  });

  it("suffixes a conflicting Discord display name", async () => {
    fakeDiscord({ id: "111111111111111111", global_name: "same_name" });
    const first = await login();
    expect(first.user.username).toBe("same_name");
    fakeDiscord({ id: "222222222222222222", global_name: "same_name" });
    const second = await login();
    expect(second.user.username).not.toBe("same_name");
    expect(second.user.username).toMatch(/^same_name_[0-9]+$/);
  });

  it("rejects a Discord 401 and never creates a profile", async () => {
    fakeDiscord({}, "another-token");
    const response = await api("/v1/auth/discord", {
      method: "POST",
      body: { access_token: "discord-access-token" },
    });
    expect(response.status).toBe(401);
    expect(await response.json()).toEqual({ error: "unauthorized" });
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM profiles").first()).toEqual({
      n: 0,
    });
  });

  it("rejects a token minted for another Discord application", async () => {
    fakeDiscord({}, "discord-access-token", {
      applicationId: "999999999999999999",
    });
    const response = await api("/v1/auth/discord", {
      method: "POST",
      body: { access_token: "discord-access-token" },
    });
    expect(response.status).toBe(401);
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM profiles").first()).toEqual({
      n: 0,
    });
  });

  it("rejects a token without identify or with an expired grant", async () => {
    fakeDiscord({}, "discord-access-token", { scopes: ["email"] });
    const missingScope = await api("/v1/auth/discord", {
      method: "POST",
      body: { access_token: "discord-access-token" },
    });
    expect(missingScope.status).toBe(401);

    fakeDiscord({}, "discord-access-token", {
      expires: new Date(Date.now() - 60_000).toISOString(),
    });
    const expired = await api("/v1/auth/discord", {
      method: "POST",
      body: { access_token: "discord-access-token" },
    });
    expect(expired.status).toBe(401);
  });

  it("fails closed when the Discord application id is not configured", () => {
    expect(() => requireDiscordClientId("")).toThrowError(
      expect.objectContaining({ status: 500 }),
    );
    expect(requireDiscordClientId(" 123 ")).toBe("123");
  });

  it("rotates refresh tokens and revokes the chain on replay", async () => {
    fakeDiscord();
    const session = await login();
    const rotated = await refresh(session.refresh_token);
    expect(rotated.status).toBe(200);
    const next = (await rotated.json()) as SessionBody;
    expect(next.refresh_token).not.toBe(session.refresh_token);

    const replay = await refresh(session.refresh_token);
    expect(replay.status).toBe(401);
    expect((await refresh(next.refresh_token)).status).toBe(401);
  });

  it("signs out by revoking the refresh token", async () => {
    fakeDiscord();
    const session = await login();
    const out = await api("/v1/auth/logout", {
      method: "POST",
      body: { refresh_token: session.refresh_token },
    });
    expect(out.status).toBe(204);
    expect((await refresh(session.refresh_token)).status).toBe(401);
  });

  it("keeps at most ten active sessions per user", async () => {
    fakeDiscord();
    const sessions: SessionBody[] = [];
    for (let index = 0; index < 12; index += 1) {
      sessions.push(await login());
    }
    const active = await env.DB.prepare(
      "SELECT COUNT(*) AS n FROM sessions WHERE rotated_at IS NULL",
    ).first<{ n: number }>();
    expect(active?.n).toBe(10);
    expect((await refresh(sessions[0]!.refresh_token)).status).toBe(401);
    expect((await refresh(sessions[11]!.refresh_token)).status).toBe(200);
  });

  it("throttles auth routes with the unauthenticated limiter", async () => {
    const { setRateLimitersForTests } = await import("../src/limits");
    const { fixedLimiter } = await import("./rate");
    setRateLimitersForTests({ unauthenticated: fixedLimiter(false) });
    try {
      const response = await api("/v1/auth/discord", {
        method: "POST",
        body: { access_token: "discord-access-token" },
      });
      expect(response.status).toBe(429);
      expect(await response.json()).toEqual({
        error: "limit",
        limit: "unauthenticated",
      });
    } finally {
      setRateLimitersForTests(null);
    }
  });

  it("uses the session issuer constants", () => {
    expect(TEST_ISSUER).toBe("https://aurora-cloud");
  });
});
