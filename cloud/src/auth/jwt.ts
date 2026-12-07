import { HttpError } from "../http";
import { getSigningKey } from "./jwks";

/**
 * Verifies a Clerk session JWT (RS256) with WebCrypto. No passwords or Clerk
 * SDKs are involved: only `iss`, `exp`, `nbf`, optional `aud`/`azp` and the
 * signature are checked here.
 */
export interface JwtClaims {
  iss: string;
  sub: string;
  exp: number;
  nbf?: number;
  iat?: number;
  aud?: string | string[];
  azp?: string;
  [claim: string]: unknown;
}

export interface VerifyOptions {
  issuer: string;
  jwksUrl: string;
  audience?: string;
  now?: number;
}

const CLOCK_SKEW_SECONDS = 60;
const MAX_SUBJECT_LENGTH = 256;
const TEXT_DECODER = new TextDecoder("utf-8", {
  fatal: true,
  ignoreBOM: false,
});

function unauthorized(): HttpError {
  return new HttpError(401, "unauthorized");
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

function decodeJsonSegment(segment: string): Record<string, unknown> {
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

function audienceMatches(claims: JwtClaims, audience: string): boolean {
  if (claims.azp === audience) return true;
  if (typeof claims.aud === "string") return claims.aud === audience;
  if (Array.isArray(claims.aud)) return claims.aud.includes(audience);
  return false;
}

export async function verifyJwt(
  token: string,
  options: VerifyOptions,
): Promise<JwtClaims> {
  const parts = token.split(".");
  if (parts.length !== 3) throw unauthorized();
  const [headerPart, payloadPart, signaturePart] = parts as [
    string,
    string,
    string,
  ];
  const header = decodeJsonSegment(headerPart);
  if (header.alg !== "RS256") throw unauthorized();
  if (header.crit !== undefined) throw unauthorized();
  const kid = header.kid;
  if (typeof kid !== "string" || kid.length === 0) throw unauthorized();

  const signingKey = await getSigningKey(
    options.jwksUrl,
    kid,
    options.now ?? Date.now(),
  );
  let cryptoKey: CryptoKey;
  try {
    cryptoKey = await crypto.subtle.importKey(
      "jwk",
      signingKey,
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["verify"],
    );
  } catch {
    throw unauthorized();
  }
  const signature = decodeBase64Url(signaturePart);
  const signed = new TextEncoder().encode(`${headerPart}.${payloadPart}`);
  let valid = false;
  try {
    valid = await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      cryptoKey,
      signature,
      signed,
    );
  } catch {
    valid = false;
  }
  if (!valid) throw unauthorized();

  const claims = decodeJsonSegment(payloadPart) as JwtClaims;
  const nowSeconds = Math.floor((options.now ?? Date.now()) / 1000);
  if (typeof claims.iss !== "string" || claims.iss !== options.issuer) {
    throw unauthorized();
  }
  if (typeof claims.sub !== "string" || claims.sub.length === 0) {
    throw unauthorized();
  }
  if (claims.sub.length > MAX_SUBJECT_LENGTH) throw unauthorized();
  if (typeof claims.exp !== "number" || !Number.isFinite(claims.exp)) {
    throw unauthorized();
  }
  if (claims.exp + CLOCK_SKEW_SECONDS < nowSeconds) throw unauthorized();
  if (
    claims.nbf !== undefined &&
    (typeof claims.nbf !== "number" ||
      !Number.isFinite(claims.nbf) ||
      claims.nbf - CLOCK_SKEW_SECONDS > nowSeconds)
  ) {
    throw unauthorized();
  }
  if (
    options.audience !== undefined &&
    options.audience !== "" &&
    !audienceMatches(claims, options.audience)
  ) {
    throw unauthorized();
  }
  return claims;
}
