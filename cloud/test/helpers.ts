import { SELF } from "cloudflare:test";
import { expect } from "vitest";

import { resetJwksCacheForTests, setJwksFetcherForTests } from "../src/auth/jwks";

export const TEST_ISSUER = "https://clerk.test";
export const TEST_KID = "test-key-1";

const TEXT_ENCODER = new TextEncoder();

export interface TestKeys {
  privateKey: CryptoKey;
  publicJwk: JsonWebKey;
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

async function createTestKeys(): Promise<TestKeys> {
  const pair = (await crypto.subtle.generateKey(
    {
      name: "RSASSA-PKCS1-v1_5",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  )) as CryptoKeyPair;
  const jwk = (await crypto.subtle.exportKey("jwk", pair.publicKey)) as JsonWebKey;
  return {
    privateKey: pair.privateKey,
    publicJwk: {
      ...jwk,
      kid: TEST_KID,
      alg: "RS256",
      use: "sig",
    } as unknown as JsonWebKey,
  };
}

export interface TokenOptions {
  iss?: string;
  exp?: number;
  nbf?: number;
  aud?: string | string[];
  azp?: string;
  kid?: string;
  alg?: string;
  now?: number;
}

export async function signToken(
  keys: TestKeys,
  userId: string,
  options: TokenOptions = {},
): Promise<string> {
  const now = options.now ?? Math.floor(Date.now() / 1000);
  const header = {
    alg: options.alg ?? "RS256",
    typ: "JWT",
    kid: options.kid ?? TEST_KID,
  };
  const payload: Record<string, unknown> = {
    iss: options.iss ?? TEST_ISSUER,
    sub: userId,
    iat: now - 10,
    exp: options.exp ?? now + 3600,
  };
  if (options.nbf !== undefined) payload.nbf = options.nbf;
  if (options.aud !== undefined) payload.aud = options.aud;
  if (options.azp !== undefined) payload.azp = options.azp;
  const signingInput = `${encodeSegment(header)}.${encodeSegment(payload)}`;
  if (options.alg === "none") return `${signingInput}.`;
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    keys.privateKey,
    TEXT_ENCODER.encode(signingInput),
  );
  return `${signingInput}.${base64Url(signature)}`;
}

export interface JwksHandle {
  keys: TestKeys;
  fetchCount: () => number;
  install: () => void;
}

export async function installTestJwks(keys?: TestKeys): Promise<JwksHandle> {
  const resolved = keys ?? (await createTestKeys());
  let count = 0;
  setJwksFetcherForTests(async () => {
    count += 1;
    return { keys: [resolved.publicJwk] };
  });
  return {
    keys: resolved,
    fetchCount: () => count,
    install: () => {
      setJwksFetcherForTests(async () => {
        count += 1;
        return { keys: [resolved.publicJwk] };
      });
    },
  };
}

export function resetAuth(): void {
  resetJwksCacheForTests();
}

export interface ApiOptions {
  method?: "GET" | "POST" | "PUT" | "DELETE" | "OPTIONS";
  token?: string;
  body?: unknown;
  headers?: Record<string, string>;
  rawBody?: string;
}

export async function api(
  path: string,
  options: ApiOptions = {},
): Promise<Response> {
  const headers = new Headers(options.headers);
  if (options.token !== undefined) {
    headers.set("Authorization", `Bearer ${options.token}`);
  }
  let body: string | undefined;
  if (options.rawBody !== undefined) {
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
  const token = await signToken(keys, userId);
  const response = await api("/me", {
    method: "PUT",
    token,
    body: { username },
  });
  expect(response.status).toBe(200);
  return token;
}
