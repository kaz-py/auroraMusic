import {
  authenticate,
  authenticateToken,
  webSocketToken,
} from "./auth";
import { handlerEnv, type Handler, type RequestContext } from "./context";
import { createScopedDb } from "./db/scoped_db";
import type { Env } from "./env";
import {
  clientIp,
  json,
  toResponse,
  tooManyRequests,
} from "./http";
import { allowRate } from "./limits";

export interface RouteDef {
  readonly method: "GET" | "POST" | "PUT" | "DELETE";
  readonly path: string;
  readonly handler: Handler;
  /** `/health` is the only public route. */
  readonly auth?: boolean;
  /** WebSocket handshakes carry the JWT in the query or subprotocol. */
  readonly allowQueryToken?: boolean;
}

interface PathMatch {
  readonly route: RouteDef;
  readonly params: Record<string, string>;
}

function normalizePath(pathname: string): string {
  if (pathname.length > 1 && pathname.endsWith("/")) {
    return pathname.slice(0, -1);
  }
  return pathname;
}

function splitPath(path: string): string[] {
  return path.split("/").filter((segment) => segment.length > 0);
}

function matchPath(
  route: RouteDef,
  segments: readonly string[],
): Record<string, string> | null {
  const pattern = splitPath(route.path);
  if (pattern.length !== segments.length) return null;
  const params: Record<string, string> = {};
  for (let index = 0; index < pattern.length; index += 1) {
    const expected = pattern[index] as string;
    const actual = segments[index] as string;
    if (expected.startsWith(":")) {
      let decoded: string;
      try {
        decoded = decodeURIComponent(actual);
      } catch {
        return null;
      }
      if (decoded.length === 0) return null;
      params[expected.slice(1)] = decoded;
      continue;
    }
    if (expected !== actual) return null;
  }
  return params;
}

function methodNotAllowed(routes: readonly RouteDef[]): Response {
  return json(
    { error: "method_not_allowed" },
    {
      status: 405,
      headers: { Allow: routes.map((route) => route.method).join(", ") },
    },
  );
}

async function guardUnauthenticated(
  env: Env,
  request: Request,
): Promise<boolean> {
  return await allowRate(env, "unauthenticated", clientIp(request));
}

export async function handleRequest(
  request: Request,
  env: Env,
  routes: readonly RouteDef[],
): Promise<Response> {
  if (request.method === "OPTIONS") {
    return json({ error: "cors_disabled" }, { status: 405 });
  }
  const url = new URL(request.url);
  const segments = splitPath(normalizePath(url.pathname));
  const pathMatches: PathMatch[] = [];
  for (const route of routes) {
    const params = matchPath(route, segments);
    if (params !== null) pathMatches.push({ route, params });
  }
  const match = pathMatches.find((entry) => entry.route.method === request.method);
  if (!match) {
    if (pathMatches.length > 0) {
      return methodNotAllowed(pathMatches.map((entry) => entry.route));
    }
    return json({ error: "not_found" }, { status: 404 });
  }
  const route = match.route;

  if (route.auth === false) {
    try {
      return await route.handler({
        request,
        env: handlerEnv(env),
        url,
        user: {
          id: "",
          claims: { iss: "", sub: "", iat: 0, exp: 0, typ: "" },
        },
        db: createScopedDb(env, ""),
        params: match.params,
      });
    } catch (error) {
      return toResponse(error);
    }
  }

  let user;
  try {
    const token = route.allowQueryToken ? webSocketToken(request) : undefined;
    user =
      token === undefined
        ? await authenticate(request, env)
        : await authenticateToken(token, env);
  } catch (error) {
    if (!(await guardUnauthenticated(env, request))) {
      return toResponse(
        tooManyRequests("unauthenticated", 60),
      );
    }
    return toResponse(error);
  }

  if (!(await allowRate(env, "general", user.id))) {
    return toResponse(tooManyRequests("general", 60));
  }

  const context: RequestContext = {
    request,
    env: handlerEnv(env),
    url,
    user,
    db: createScopedDb(env, user.id),
    params: match.params,
  };
  try {
    return await route.handler(context);
  } catch (error) {
    return toResponse(error);
  }
}
