import { SELF } from "cloudflare:test";
import { expect } from "vitest";

import { setDiscordFetcherForTests } from "../src/auth/discord";
import {
  SESSION_ISSUER,
  SESSION_TOKEN_TYPE,
  signAccessToken,
} from "../src/auth/session";

export const TEST_ISSUER = SESSION_ISSUER;
export const TEST_SESSION_KEY =
  "aurora-test-session-signing-key-at-least-32-bytes-long";

const TEXT_ENCODER = new TextEncoder();

export interface TestKeys {
  signingKey: string;
}

function base64Url(value: ArrayBuffer | Uint8Array): string {
  const bytes = value instanceof Uint8Array ? value : new Uint8Array(value);
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function encodeSegment(value: unknown): string {
  return base64Url(TEXT_ENCODER.encode(JSON.stringify(value)));
}

export function unsignedToken(
  header: Record<string, unknown>,
  payload: Record<string, unknown>,
): string {
  return `${encodeSegment(header)}.${encodeSegment(payload)}.`;
}

export interface TokenOptions {
  iss?: string;
  exp?: number;
  nbf?: number;
  now?: number;
  alg?: string;
  headerTyp?: string;
  typ?: string;
}

/** Signs a session access token with the test key (mirrors the Worker). */
export async function signSessionToken(
  keys: TestKeys,
  userId: string,
  options: TokenOptions = {},
): Promise<string> {
  if (
    options.iss === undefined &&
    options.exp === undefined &&
    options.nbf === undefined &&
    options.alg === undefined &&
    options.headerTyp === undefined &&
    options.typ === undefined
  ) {
    return await signAccessToken(userId, keys.signingKey, options.now);
  }
  const now = options.now ?? Math.floor(Date.now() / 1000);
  const header = {
    alg: options.alg ?? "HS256",
    typ: options.headerTyp ?? "at+jwt",
  };
  const payload: Record<string, unknown> = {
    iss: options.iss ?? TEST_ISSUER,
    sub: userId,
    iat: now - 10,
    exp: options.exp ?? now + 3600,
    typ: options.typ ?? SESSION_TOKEN_TYPE,
  };
  if (options.nbf !== undefined) payload.nbf = options.nbf;
  const signingInput = `${encodeSegment(header)}.${encodeSegment(payload)}`;
  if (options.alg === "none") return `${signingInput}.`;
  if (options.alg !== undefined && options.alg !== "HS256") {
    return `${signingInput}.${base64Url(TEXT_ENCODER.encode("not-a-signature"))}`;
  }
  const key = await crypto.subtle.importKey(
    "raw",
    TEXT_ENCODER.encode(keys.signingKey),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    TEXT_ENCODER.encode(signingInput),
  );
  return `${signingInput}.${base64Url(new Uint8Array(signature))}`;
}

export interface SessionHandle {
  keys: TestKeys;
}

export async function installTestSession(): Promise<SessionHandle> {
  return { keys: { signingKey: TEST_SESSION_KEY } };
}

export function resetSessionAuth(): void {
  setDiscordFetcherForTests(null);
}

export interface ApiOptions {
  method?: "GET" | "POST" | "PUT" | "DELETE" | "OPTIONS";
  token?: string;
  body?: unknown;
  headers?: Record<string, string>;
  rawBody?: string;
  rawBytes?: Uint8Array;
}

export async function api(
  path: string,
  options: ApiOptions = {},
): Promise<Response> {
  const headers = new Headers(options.headers);
  if (options.token !== undefined) {
    headers.set("Authorization", `Bearer ${options.token}`);
  }
  let body: string | Uint8Array | undefined;
  if (options.rawBytes !== undefined) {
    body = options.rawBytes;
  } else if (options.rawBody !== undefined) {
    body = options.rawBody;
    if (!headers.has("Content-Type")) {
      headers.set("Content-Type", "application/json");
    }
  } else if (options.body !== undefined) {
    body = JSON.stringify(options.body);
    headers.set("Content-Type", "application/json");
  }
  return await SELF.fetch(`https://aurora.test${path}`, {
    method: options.method ?? "GET",
    headers,
    body,
  });
}

export async function registerUser(
  keys: TestKeys,
  userId: string,
  username: string,
): Promise<string> {
  const token = await signSessionToken(keys, userId);
  const response = await api("/me", {
    method: "PUT",
    token,
    body: { username },
  });
  expect(response.status).toBe(200);
  return token;
}
