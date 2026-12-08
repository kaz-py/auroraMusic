import { badRequest, HttpError, unauthorized } from "../http";

/**
 * One call to Discord's `/oauth2/@me` during sign-in. The response proves the
 * token belongs to this application (not merely to some other Discord app that
 * also asked for `identify`) and that the grant has not expired.
 */
export interface DiscordUser {
  id: string;
  username: string;
  globalName: string | null;
  avatar: string | null;
}

export const DEFAULT_DISCORD_API_BASE = "https://discord.com/api";

const PROFILE_TIMEOUT_MS = 5_000;
const MAX_DISCORD_ID_LENGTH = 32;
const USERNAME_PATTERN = /^[a-z0-9_.]{3,24}$/;

/** Raw `/oauth2/@me` JSON; tests inject it instead of calling Discord. */
export type DiscordFetcher = (
  baseUrl: string,
  accessToken: string,
) => Promise<unknown>;

async function defaultFetcher(
  baseUrl: string,
  accessToken: string,
): Promise<unknown> {
  let response: Response;
  try {
    response = await fetch(`${baseUrl}/oauth2/@me`, {
      headers: { Authorization: `Bearer ${accessToken}`, Accept: "application/json" },
      signal: AbortSignal.timeout(PROFILE_TIMEOUT_MS),
    });
  } catch {
    throw unauthorized();
  }
  if (response.status !== 200) throw unauthorized();
  try {
    return (await response.json()) as unknown;
  } catch {
    throw unauthorized();
  }
}

let fetcher: DiscordFetcher = defaultFetcher;

/** Tests replace the outbound HTTP call with a deterministic fake. */
export function setDiscordFetcherForTests(next: DiscordFetcher | null): void {
  fetcher = next ?? defaultFetcher;
}

/** Missing or blank configuration fails closed instead of accepting tokens. */
export function requireDiscordClientId(value: string | undefined | null): string {
  const clientId = value?.trim() ?? "";
  if (clientId.length === 0) {
    throw new HttpError(500, "server_misconfigured");
  }
  return clientId;
}

function recordOf(value: unknown): Record<string, unknown> | null {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    return null;
  }
  return value as Record<string, unknown>;
}

function combineScopes(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  const scopes: string[] = [];
  for (const entry of value) {
    if (typeof entry === "string") {
      scopes.push(...entry.split(/\s+/).filter((scope) => scope.length > 0));
    }
  }
  return scopes;
}

function expiresInFuture(value: unknown, now: number): boolean {
  if (typeof value === "number" && Number.isFinite(value)) {
    // Discord currently sends an ISO string, but accept seconds or millis too.
    const millis = value < 1_000_000_000_000 ? value * 1000 : value;
    return millis > now;
  }
  if (typeof value === "string" && value.trim() !== "") {
    const parsed = Date.parse(value);
    return Number.isFinite(parsed) && parsed > now;
  }
  return false;
}

/**
 * Validates `/oauth2/@me`: the token must belong to our application, carry the
 * `identify` scope and still be valid. Any mismatch is an authentication
 * failure, so a token minted for another Discord app can never sign in here.
 */
export function parseDiscordOauthMe(
  body: unknown,
  clientId: string,
  now: number = Date.now(),
): DiscordUser {
  const record = recordOf(body);
  if (record === null) throw unauthorized();
  const application = recordOf(record.application);
  if (application === null || application.id !== clientId) {
    throw unauthorized();
  }
  if (!combineScopes(record.scopes).includes("identify")) {
    throw unauthorized();
  }
  if (!expiresInFuture(record.expires, now)) throw unauthorized();
  const user = recordOf(record.user);
  if (user === null) throw unauthorized();
  const id = typeof user.id === "string" ? user.id.trim() : "";
  if (id.length === 0 || id.length > MAX_DISCORD_ID_LENGTH) throw unauthorized();
  if (!/^[0-9]+$/.test(id)) throw unauthorized();
  const username = typeof user.username === "string" ? user.username : "";
  const globalName =
    typeof user.global_name === "string" && user.global_name.trim() !== ""
      ? user.global_name
      : null;
  const avatar =
    typeof user.avatar === "string" && user.avatar.length > 0
      ? user.avatar
      : null;
  return { id, username, globalName, avatar };
}

export async function fetchDiscordUser(
  baseUrl: string,
  accessToken: string,
  clientId: string,
  now: number = Date.now(),
): Promise<DiscordUser> {
  const body = await fetcher(baseUrl, accessToken);
  return parseDiscordOauthMe(body, clientId, now);
}

export function discordUserId(discordId: string): string {
  return `discord:${discordId}`;
}

export function discordAvatarUrl(
  discordId: string,
  avatar: string | null,
): string | null {
  if (avatar === null || !/^[A-Za-z0-9_]+$/.test(avatar)) return null;
  return `https://cdn.discordapp.com/avatars/${discordId}/${avatar}.png?size=128`;
}

/** Discord display name scoped to the Worker profile rules. */
export function discordUsername(user: DiscordUser): string {
  return sanitizeUsername(user.globalName ?? user.username, user.id);
}

/**
 * Profile usernames are lowercase `[a-z0-9_.]` and 3..24 characters. A
 * fallback suffix from the Discord id keeps otherwise unusable names valid.
 */
export function sanitizeUsername(raw: string, discordId: string): string {
  let name = raw
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_.]+/g, "_")
    .replace(/^[_.]+|[_.]+$/g, "");
  if (name.length < 3) {
    const suffix = discordId.replace(/[^0-9]/g, "").slice(-6);
    name = `${name}u${suffix}`.replace(/^[_.]+|[_.]+$/g, "");
    if (name.length < 3) name = name.padEnd(3, "0");
  }
  if (name.length > 24) name = name.slice(0, 24);
  return USERNAME_PATTERN.test(name) ? name : `user${discordId.slice(-6)}`;
}

/** Candidate for retry attempts after a `username_taken` conflict. */
export function usernameCandidate(base: string, discordId: string, attempt: number): string {
  if (attempt === 0) return base;
  const suffix = `_${discordId.slice(-Math.min(12, 3 + attempt))}`;
  const candidate = `${base.slice(0, 24 - suffix.length)}${suffix}`;
  return USERNAME_PATTERN.test(candidate) ? candidate : `user${discordId.slice(-6)}`;
}

export function accessTokenField(value: unknown): string {
  if (typeof value !== "string") throw badRequest("invalid_field");
  const token = value.trim();
  if (token.length < 10 || token.length > 512 || /\s/.test(token)) {
    throw badRequest("invalid_field");
  }
  return token;
}

export function deviceLabelField(value: unknown): string {
  if (value === undefined || value === null) return "device";
  if (typeof value !== "string") throw badRequest("invalid_field");
  const label = value.trim().replace(/[^A-Za-z0-9 ._:-]+/g, "");
  if (label.length === 0) return "device";
  return label.slice(0, 64);
}
