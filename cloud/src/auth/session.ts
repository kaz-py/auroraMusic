import { HttpError } from "../http";

/**
 * Aurora session tokens.
 *
 * Access tokens are JWTs signed with HS256 using the `SESSION_SIGNING_KEY`
 * Wrangler secret. Refresh tokens are opaque 32-byte values stored only as a
 * SHA-256 hash, so a database leak cannot be replayed.
 */
export const SESSION_ISSUER = "https://aurora-cloud";
export const SESSION_ACCESS_TTL_SECONDS = 60 * 60;
export const SESSION_REFRESH_TTL_MS = 90 * 24 * 60 * 60 * 1000;
export const SESSION_TOKEN_TYPE = "aurora-access";

const CLOCK_SKEW_SECONDS = 60;
const MIN_KEY_BYTES = 32;
const MAX_SUBJECT_LENGTH = 256;
const TEXT_ENCODER = new TextEncoder();
const TEXT_DECODER = new TextDecoder("utf-8", { fatal: true, ignoreBOM: false });

export interface SessionClaims {
  iss: string;
  sub: string;
  iat: number;
  exp: number;
  nbf?: number;
  typ: string;
  [claim: string]: unknown;
}

function unauthorized(): HttpError {
  return new HttpError(401, "unauthorized");
}

export function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function decodeBase64Url(value: string): Uint8Array {
  if (!/^[A-Za-z0-9_-]*$/.test(value)) throw unauthorized();
  const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized + "=".repeat((4 - (normalized.length % 4)) % 4);
  let binary: string;
  try {
    binary = atob(padded);
  } catch {
    throw unauthorized();
  }
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    bytes[index] = binary.charCodeAt(index);
  }
  return bytes;
}

function encodeSegment(value: unknown): string {
  return base64Url(TEXT_ENCODER.encode(JSON.stringify(value)));
}

function decodeSegment(segment: string): Record<string, unknown> {
  let parsed: unknown;
  try {
    parsed = JSON.parse(TEXT_DECODER.decode(decodeBase64Url(segment))) as unknown;
  } catch {
    throw unauthorized();
  }
  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
    throw unauthorized();
  }
  return parsed as Record<string, unknown>;
}

async function signingKey(secret: string): Promise<CryptoKey> {
  const bytes = TEXT_ENCODER.encode(secret);
  if (bytes.byteLength < MIN_KEY_BYTES) {
    // A missing or short secret is a deployment error, not a client error.
    throw new HttpError(500, "session_key_invalid");
  }
  return await crypto.subtle.importKey(
    "raw",
    bytes,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign", "verify"],
  );
}

function nowSeconds(now: number): number {
  return Math.floor(now / 1000);
}

/** Signs a short-lived Aurora access token with the configured secret. */
export async function signAccessToken(
  userId: string,
  secret: string,
  now: number = Date.now(),
): Promise<string> {
  if (userId.length === 0 || userId.length > MAX_SUBJECT_LENGTH) {
    throw unauthorized();
  }
  const issued = nowSeconds(now);
  const header = { alg: "HS256", typ: "at+jwt" };
  const payload: SessionClaims = {
    iss: SESSION_ISSUER,
    sub: userId,
    iat: issued,
    exp: issued + SESSION_ACCESS_TTL_SECONDS,
    typ: SESSION_TOKEN_TYPE,
  };
  const input = `${encodeSegment(header)}.${encodeSegment(payload)}`;
  const signature = await crypto.subtle.sign(
    "HMAC",
    await signingKey(secret),
    TEXT_ENCODER.encode(input),
  );
  return `${input}.${base64Url(new Uint8Array(signature))}`;
}

/**
 * Verifies the signature and every claim. Only HS256 is accepted; the header
 * `typ` must be `at+jwt` and the payload `typ` must be `aurora-access`.
 */
export async function verifyAccessToken(
  token: string,
  secret: string,
  now: number = Date.now(),
): Promise<SessionClaims> {
  const parts = token.split(".");
  if (parts.length !== 3) throw unauthorized();
  const [headerPart, payloadPart, signaturePart] = parts as [
    string,
    string,
    string,
  ];
  const header = decodeSegment(headerPart);
  if (header.alg !== "HS256") throw unauthorized();
  if (header.typ !== "at+jwt" || header.crit !== undefined) throw unauthorized();

  let valid = false;
  try {
    valid = await crypto.subtle.verify(
      "HMAC",
      await signingKey(secret),
      decodeBase64Url(signaturePart),
      TEXT_ENCODER.encode(`${headerPart}.${payloadPart}`),
    );
  } catch {
    valid = false;
  }
  if (!valid) throw unauthorized();

  const claims = decodeSegment(payloadPart) as SessionClaims;
  const current = nowSeconds(now);
  if (claims.iss !== SESSION_ISSUER) throw unauthorized();
  if (claims.typ !== SESSION_TOKEN_TYPE) throw unauthorized();
  if (typeof claims.sub !== "string" || claims.sub.length === 0) {
    throw unauthorized();
  }
  if (claims.sub.length > MAX_SUBJECT_LENGTH) throw unauthorized();
  if (typeof claims.exp !== "number" || !Number.isFinite(claims.exp)) {
    throw unauthorized();
  }
  if (claims.exp + CLOCK_SKEW_SECONDS < current) throw unauthorized();
  if (
    claims.nbf !== undefined &&
    (typeof claims.nbf !== "number" ||
      !Number.isFinite(claims.nbf) ||
      claims.nbf - CLOCK_SKEW_SECONDS > current)
  ) {
    throw unauthorized();
  }
  return claims;
}

/** Random 32-byte refresh token, base64url without padding. */
export function randomToken(bytes = 32): string {
  const value = new Uint8Array(bytes);
  crypto.getRandomValues(value);
  return base64Url(value);
}

/** Opaque session id (not a secret, only used internally). */
export function randomSessionId(): string {
  const value = new Uint8Array(16);
  crypto.getRandomValues(value);
  return [...value].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

/** SHA-256 of a refresh token as lowercase hex. */
export async function hashToken(token: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    TEXT_ENCODER.encode(token),
  );
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}
