import type { Env, RateLimitBinding } from "./env";
import { tooManyRequests } from "./http";

/**
 * Hard free-plan limits. The numbers are deliberately conservative: a single
 * active client must stay well below 300 requests per day so several hundred
 * users fit in the Workers/D1 free tier (see docs/cloud.md).
 */
export const GENERAL_RATE_PER_MINUTE = 60;
export const WRITE_RATE_PER_MINUTE = 10;
export const UNAUTHENTICATED_RATE_PER_MINUTE = 20;
export const ROOMS_RATE_PER_MINUTE = 5;

export const DAILY_MESSAGES = 200;
export const DAILY_SYNC_POSTS = 300;
export const DAILY_ROOMS = 20;
export const ROOMS_PER_HOUR = 5;

export const MAX_JAM_MEMBERS = 15;
export const MAX_SYNC_BATCH = 200;
export const MAX_SYNC_PAGE = 500;
export const MAX_MESSAGES_PAGE = 50;
export const MAX_SEARCH_RESULTS = 20;

export const PRESENCE_TTL_MS = 5 * 60_000;
export const MESSAGE_TTL_MS = 30 * 24 * 60 * 60_000;
export const JAM_INVITE_TTL_MS = 2 * 60 * 60_000;
export const JAM_ROOM_TTL_MS = 2 * 60 * 60_000;
export const JAM_IDLE_SOCKET_MS = 10 * 60_000;
export const JAM_MAX_SIGNAL_BYTES = 16 * 1024;
export const SYNC_TOMBSTONE_RETENTION_MS = 90 * 24 * 60 * 60_000;
export const USAGE_RETENTION_DAYS = 7;

export const SYNC_TRIM_LIMITS = {
  favorites: 10_000,
  playlists: 300,
  history: 500,
} as const;

export const BODY_LIMIT_BYTES = 64 * 1024;
export const SYNC_BODY_LIMIT_BYTES = 512 * 1024;

export type RateLimitName = "general" | "write" | "rooms" | "unauthenticated";

type Limiters = Record<RateLimitName, RateLimitBinding>;

export type RateLimitEnv = Pick<
  Env,
  "RATE_GENERAL" | "RATE_WRITE" | "RATE_ROOMS" | "RATE_UNAUTH"
>;

const RETRY_AFTER_SECONDS: Record<RateLimitName, number> = {
  general: 60,
  write: 60,
  rooms: 60,
  unauthenticated: 60,
};

let testLimiters: Partial<Limiters> | null = null;

/**
 * Tests run inside Miniflare, which has no Rate Limiting binding. They install
 * simple recorders here; production always uses the real bindings.
 */
export function setRateLimitersForTests(
  limiters: Partial<Limiters> | null,
): void {
  testLimiters = limiters;
}

function bindingFor(
  env: RateLimitEnv,
  name: RateLimitName,
): RateLimitBinding | undefined {
  if (testLimiters && testLimiters[name]) return testLimiters[name];
  switch (name) {
    case "general":
      return env.RATE_GENERAL;
    case "write":
      return env.RATE_WRITE;
    case "rooms":
      return env.RATE_ROOMS;
    case "unauthenticated":
      return env.RATE_UNAUTH;
  }
}

export async function allowRate(
  env: RateLimitEnv,
  name: RateLimitName,
  key: string,
): Promise<boolean> {
  const binding = bindingFor(env, name);
  if (!binding) return true;
  try {
    const result = await binding.limit({ key: `${name}:${key}` });
    return result.success;
  } catch {
    // Fail closed: a broken limiter must not become an unlimited endpoint.
    return false;
  }
}

export async function enforceRate(
  env: RateLimitEnv,
  name: RateLimitName,
  key: string,
): Promise<void> {
  if (!(await allowRate(env, name, key))) {
    throw tooManyRequests(name, RETRY_AFTER_SECONDS[name]);
  }
}

/** UTC day key (YYYY-MM-DD) used by usage_daily. */
export function dayKey(now: number): string {
  return new Date(now).toISOString().slice(0, 10);
}

/** Day key for `days` before `now`, used by the cleanup cron. */
export function dayKeyBefore(now: number, days: number): string {
  return dayKey(now - days * 24 * 60 * 60_000);
}

/** Retry hint for a daily cap: seconds until the next UTC midnight. */
export function secondsUntilReset(now: number): number {
  const date = new Date(now);
  const nextMidnight = Date.UTC(
    date.getUTCFullYear(),
    date.getUTCMonth(),
    date.getUTCDate() + 1,
  );
  return Math.max(60, Math.ceil((nextMidnight - now) / 1000));
}

export function dailyLimit(limit: string, now: number): ReturnType<
  typeof tooManyRequests
> {
  return tooManyRequests(limit, secondsUntilReset(now));
}
