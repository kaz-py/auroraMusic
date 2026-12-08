export interface RateLimitBinding {
  limit(options: { key: string; delta?: number }): Promise<{ success: boolean }>;
}

export interface Env {
  DB: D1Database;
  JAM_ROOM: DurableObjectNamespace;
  RATE_GENERAL?: RateLimitBinding;
  RATE_WRITE?: RateLimitBinding;
  RATE_ROOMS?: RateLimitBinding;
  RATE_UNAUTH?: RateLimitBinding;
  /**
   * HMAC secret for Aurora session access tokens. Wrangler secret, at least
   * 32 bytes. Never commit a real value.
   */
  SESSION_SIGNING_KEY: string;
  /** Discord application id; tokens from any other app are rejected. */
  DISCORD_CLIENT_ID: string;
  /** Discord API origin, overridable in tests. */
  DISCORD_API_BASE?: string;
}
