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
  CLERK_ISSUER: string;
  CLERK_JWKS_URL: string;
  CLERK_AUDIENCE?: string;
}
