import type { Env } from "../env";
import { unauthorized } from "../http";
import { verifyJwt, type JwtClaims } from "./jwt";

export interface AuthUser {
  id: string;
  claims: JwtClaims;
}

function bearerToken(value: string | null): string {
  if (value === null) throw unauthorized();
  const match = /^Bearer\s+(\S+)$/i.exec(value.trim());
  if (!match || !match[1]) throw unauthorized();
  return match[1];
}

/** Token from `Authorization`, or from the WebSocket handshake when allowed. */
export function webSocketToken(request: Request): string {
  const authorization = request.headers.get("Authorization");
  if (authorization !== null) return bearerToken(authorization);
  const query = new URL(request.url).searchParams.get("token");
  if (query) return query;
  const protocols = request.headers.get("Sec-WebSocket-Protocol");
  if (protocols !== null) {
    for (const candidate of protocols.split(",")) {
      const trimmed = candidate.trim();
      if (trimmed.split(".").length === 3) return trimmed;
    }
  }
  throw unauthorized();
}

export async function authenticateToken(
  token: string,
  env: Env,
): Promise<AuthUser> {
  const claims = await verifyJwt(token, {
    issuer: env.CLERK_ISSUER,
    jwksUrl: env.CLERK_JWKS_URL,
    audience: env.CLERK_AUDIENCE,
  });
  return { id: claims.sub, claims };
}

export async function authenticate(
  request: Request,
  env: Env,
): Promise<AuthUser> {
  return authenticateToken(bearerToken(request.headers.get("Authorization")), env);
}
