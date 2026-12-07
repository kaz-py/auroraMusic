import type { AuthUser } from "./auth";
import type { Env } from "./env";
import type { ScopedDb } from "./db/scoped_db";

/** Everything a route may use, deliberately without the raw D1 handle. */
export type HandlerEnv = Omit<Env, "DB">;

export function handlerEnv(env: Env): HandlerEnv {
  const { DB, ...rest } = env;
  void DB;
  return rest;
}

export interface RequestContext {
  readonly request: Request;
  readonly env: HandlerEnv;
  readonly url: URL;
  readonly user: AuthUser;
  readonly db: ScopedDb;
  readonly params: Readonly<Record<string, string>>;
}

export type Handler = (
  context: RequestContext,
) => Promise<Response> | Response;
