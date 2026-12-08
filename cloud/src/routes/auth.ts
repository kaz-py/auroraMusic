import {
  accessTokenField,
  DEFAULT_DISCORD_API_BASE,
  deviceLabelField,
  discordAvatarUrl,
  discordUserId,
  discordUsername,
  fetchDiscordUser,
  requireDiscordClientId,
  usernameCandidate,
} from "../auth/discord";
import {
  SESSION_ACCESS_TTL_SECONDS,
  signAccessToken,
} from "../auth/session";
import { SessionsDb } from "../db/queries/sessions";
import { UsageQueries } from "../db/queries/usage";
import { createScopedDb } from "../db/scoped_db";
import type { ProfileRow } from "../db/types";
import type { Env } from "../env";
import {
  badRequest,
  clientIp,
  json,
  noContent,
  readJson,
  toResponse,
  tooManyRequests,
  unauthorized,
} from "../http";
import { allowRate, BODY_LIMIT_BYTES } from "../limits";
import { asObject, rejectUnknownKeys } from "../validation";

const AUTH_PREFIX = "/v1/auth";
const MAX_USERNAME_ATTEMPTS = 8;

function sessionBody(
  accessToken: string,
  refreshToken: string,
  profile: ProfileRow,
): Record<string, unknown> {
  return {
    access_token: accessToken,
    refresh_token: refreshToken,
    token_type: "Bearer",
    expires_in: SESSION_ACCESS_TTL_SECONDS,
    user: {
      id: profile.user_id,
      username: profile.username,
      avatar_url: profile.avatar_url,
    },
  };
}

function refreshTokenField(value: unknown): string {
  if (typeof value !== "string") throw badRequest("invalid_field");
  const token = value.trim();
  if (token.length < 20 || token.length > 512 || /\s/.test(token)) {
    throw badRequest("invalid_field");
  }
  return token;
}

async function signInWithDiscord(
  request: Request,
  env: Env,
  now: number,
): Promise<Response> {
  const body = asObject(await readJson(request, BODY_LIMIT_BYTES));
  rejectUnknownKeys(body, ["access_token", "device_label"]);
  const discordToken = accessTokenField(body.access_token);
  const deviceLabel = deviceLabelField(body.device_label);
  const clientId = requireDiscordClientId(env.DISCORD_CLIENT_ID);
  const base = (env.DISCORD_API_BASE ?? DEFAULT_DISCORD_API_BASE).replace(
    /\/+$/,
    "",
  );
  const user = await fetchDiscordUser(base, discordToken, clientId, now);
  const userId = discordUserId(user.id);
  const avatarUrl = discordAvatarUrl(user.id, user.avatar);
  const scoped = createScopedDb(env, userId);
  const baseName = discordUsername(user);

  let profile: ProfileRow | null = null;
  for (let attempt = 0; attempt < MAX_USERNAME_ATTEMPTS; attempt += 1) {
    try {
      profile = await scoped.profiles.upsert(
        usernameCandidate(baseName, user.id, attempt),
        avatarUrl,
        now,
      );
      break;
    } catch (error) {
      if (
        error instanceof Error &&
        "code" in error &&
        (error as { code?: unknown }).code === "username_taken"
      ) {
        continue;
      }
      throw error;
    }
  }
  if (profile === null) throw unauthorized();

  const sessions = new SessionsDb(env.DB);
  const issued = await sessions.create(userId, deviceLabel, now);
  const accessToken = await signAccessToken(
    userId,
    env.SESSION_SIGNING_KEY,
    now,
  );
  await new UsageQueries(env.DB, userId).bump(now);
  return json(sessionBody(accessToken, issued.token, profile));
}

async function refreshSession(
  request: Request,
  env: Env,
  now: number,
): Promise<Response> {
  const body = asObject(await readJson(request, BODY_LIMIT_BYTES));
  rejectUnknownKeys(body, ["refresh_token"]);
  const token = refreshTokenField(body.refresh_token);
  const sessions = new SessionsDb(env.DB);
  const previous = await sessions.findByToken(token);
  if (previous === null) throw unauthorized();
  if (previous.rotated_at !== null) {
    // Replay of an already rotated token: assume theft and revoke the chain.
    await sessions.revokeAll(previous.user_id);
    throw unauthorized();
  }
  if (previous.expires_at <= now) {
    await sessions.deleteById(previous.id, previous.user_id);
    throw unauthorized();
  }
  const issued = await sessions.rotate(previous, now);
  if (issued === null) throw unauthorized();
  const scoped = createScopedDb(env, previous.user_id);
  const profile = await scoped.profiles.get();
  if (profile === null) {
    await sessions.revokeAll(previous.user_id);
    throw unauthorized();
  }
  await new UsageQueries(env.DB, previous.user_id).bump(now);
  const accessToken = await signAccessToken(
    previous.user_id,
    env.SESSION_SIGNING_KEY,
    now,
  );
  return json(sessionBody(accessToken, issued.token, profile));
}

async function logout(request: Request, env: Env, now: number): Promise<Response> {
  const body = asObject(await readJson(request, BODY_LIMIT_BYTES));
  rejectUnknownKeys(body, ["refresh_token"]);
  const token = refreshTokenField(body.refresh_token);
  const sessions = new SessionsDb(env.DB);
  const stored = await sessions.findByToken(token);
  await sessions.revokeByToken(token);
  if (stored !== null) {
    await new UsageQueries(env.DB, stored.user_id).bump(now);
  }
  return noContent();
}

function methodNotAllowed(allow: string): Response {
  return json(
    { error: "method_not_allowed" },
    { status: 405, headers: { Allow: allow } },
  );
}

/**
 * Handles `/v1/auth/*` before the authenticated router because these routes
 * create the session the rest of the API verifies. Every route here is public
 * but throttled per IP with the unauthenticated limiter.
 */
export async function handleAuthRequest(
  request: Request,
  env: Env,
): Promise<Response | null> {
  let url: URL;
  try {
    url = new URL(request.url);
  } catch {
    return null;
  }
  if (!url.pathname.startsWith(AUTH_PREFIX)) return null;
  if (request.method === "OPTIONS") {
    return json({ error: "cors_disabled" }, { status: 405 });
  }
  if (!(await allowRate(env, "unauthenticated", clientIp(request)))) {
    return toResponse(tooManyRequests("unauthenticated", 60));
  }
  try {
    const path = url.pathname.replace(/\/+$/, "");
    const now = Date.now();
    switch (path) {
      case `${AUTH_PREFIX}/discord`:
        if (request.method !== "POST") return methodNotAllowed("POST");
        return await signInWithDiscord(request, env, now);
      case `${AUTH_PREFIX}/refresh`:
        if (request.method !== "POST") return methodNotAllowed("POST");
        return await refreshSession(request, env, now);
      case `${AUTH_PREFIX}/logout`:
        if (request.method !== "POST") return methodNotAllowed("POST");
        return await logout(request, env, now);
      default:
        return json({ error: "not_found" }, { status: 404 });
    }
  } catch (error) {
    return toResponse(error);
  }
}
