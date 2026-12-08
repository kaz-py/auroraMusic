import { badRequest, unauthorized } from "../http";

/**
 * One call to Discord's `/users/@me` during sign-in. The Discord access token
 * is used only here and never stored or logged by Aurora.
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

export type DiscordFetcher = (
  baseUrl: string,
  accessToken: string,
) => Promise<DiscordUser>;

async function defaultFetcher(
  baseUrl: string,
  accessToken: string,
): Promise<DiscordUser> {
  let response: Response;
  try {
    response = await fetch(`${baseUrl}/users/@me`, {
      headers: { Authorization: `Bearer ${accessToken}`, Accept: "application/json" },
      signal: AbortSignal.timeout(PROFILE_TIMEOUT_MS),
    });
  } catch {
    throw unauthorized();
  }
  if (!response.ok) throw unauthorized();
  let body: unknown;
  try {
    body = await response.json();
  } catch {
    throw unauthorized();
  }
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    throw unauthorized();
  }
  const record = body as Record<string, unknown>;
  const id = typeof record.id === "string" ? record.id.trim() : "";
  if (id.length === 0 || id.length > MAX_DISCORD_ID_LENGTH) throw unauthorized();
  if (!/^[0-9]+$/.test(id)) throw unauthorized();
  const username = typeof record.username === "string" ? record.username : "";
  const globalName =
    typeof record.global_name === "string" && record.global_name.trim() !== ""
      ? record.global_name
      : null;
  const avatar =
    typeof record.avatar === "string" && record.avatar.length > 0
      ? record.avatar
      : null;
  return { id, username, globalName, avatar };
}

let fetcher: DiscordFetcher = defaultFetcher;

/** Tests replace the outbound HTTP call with a deterministic fake. */
export function setDiscordFetcherForTests(next: DiscordFetcher | null): void {
  fetcher = next ?? defaultFetcher;
}

export async function fetchDiscordUser(
  baseUrl: string,
  accessToken: string,
): Promise<DiscordUser> {
  return await fetcher(baseUrl, accessToken);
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
