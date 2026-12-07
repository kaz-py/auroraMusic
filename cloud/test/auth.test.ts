import { beforeEach, describe, expect, it } from "vitest";

import { verifyJwt } from "../src/auth/jwt";
import { HttpError } from "../src/http";
import {
  api,
  installTestJwks,
  resetAuth,
  signToken,
  TEST_ISSUER,
  TEST_KID,
  unsignedToken,
} from "./helpers";

describe("Clerk JWT authentication", () => {
  let jwks: Awaited<ReturnType<typeof installTestJwks>>;

  beforeEach(async () => {
    resetAuth();
    jwks = await installTestJwks();
  });

  it("accepts a valid token", async () => {
    const token = await signToken(jwks.keys, "user_valid");
    const response = await api("/me", { token });
    expect(response.status).toBe(404);
    expect(await response.json()).toEqual({ error: "profile_required" });
  });

  it("rejects a missing token", async () => {
    const response = await api("/me");
    expect(response.status).toBe(401);
    expect(await response.json()).toEqual({ error: "unauthorized" });
  });

  it("rejects an expired token", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await signToken(jwks.keys, "user_expired", { exp: now - 120 });
    expect((await api("/me", { token })).status).toBe(401);
  });

  it("rejects a token from another issuer", async () => {
    const token = await signToken(jwks.keys, "user_iss", {
      iss: "https://eve.test",
    });
    expect((await api("/me", { token })).status).toBe(401);
  });

  it("rejects alg none and unsupported algorithms", async () => {
    const now = Math.floor(Date.now() / 1000);
    const none = unsignedToken(
      { alg: "none", typ: "JWT", kid: TEST_KID },
      { iss: TEST_ISSUER, sub: "user_none", exp: now + 600 },
    );
    expect((await api("/me", { token: none })).status).toBe(401);
    const hs = unsignedToken(
      { alg: "HS256", typ: "JWT", kid: TEST_KID },
      { iss: TEST_ISSUER, sub: "user_hs", exp: now + 600 },
    );
    expect((await api("/me", { token: hs })).status).toBe(401);
  });

  it("rejects a bad signature", async () => {
    const token = await signToken(jwks.keys, "user_bad_sig");
    const [header, payload, signature] = token.split(".") as [
      string,
      string,
      string,
    ];
    const changed = `${payload.startsWith("e") ? "f" : "e"}${payload.slice(1)}`;
    const tampered = `${header}.${changed}.${signature}`;
    expect((await api("/me", { token: tampered })).status).toBe(401);
  });

  it("rejects a token with an unknown kid", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = unsignedToken(
      { alg: "RS256", typ: "JWT", kid: "other-key" },
      { iss: TEST_ISSUER, sub: "user_kid", exp: now + 600 },
    );
    expect((await api("/me", { token })).status).toBe(401);
  });

  it("rejects a token that is not valid yet", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await signToken(jwks.keys, "user_nbf", { nbf: now + 120 });
    expect((await api("/me", { token })).status).toBe(401);
  });

  it("checks the configured audience or azp", async () => {
    const now = Date.now();
    const options = {
      issuer: TEST_ISSUER,
      jwksUrl: "https://clerk.test/.well-known/jwks.json",
      audience: "aurora",
      now,
    };
    const withAzp = await signToken(jwks.keys, "user_aud", {
      azp: "aurora",
      now: Math.floor(now / 1000),
    });
    await expect(verifyJwt(withAzp, options)).resolves.toBeTruthy();
    const without = await signToken(jwks.keys, "user_aud2", {
      now: Math.floor(now / 1000),
    });
    await expect(verifyJwt(without, options)).rejects.toBeInstanceOf(HttpError);
  });

  it("refetches JWKS on unknown kid but not more than once per minute", async () => {
    const base = Date.now();
    const options = {
      issuer: TEST_ISSUER,
      jwksUrl: "https://clerk.test/.well-known/jwks.json",
      now: base,
    };
    const valid = await signToken(jwks.keys, "user_cache", {
      now: Math.floor(base / 1000),
    });
    await verifyJwt(valid, options);
    expect(jwks.fetchCount()).toBe(1);

    const unknown = unsignedToken(
      { alg: "RS256", typ: "JWT", kid: "missing" },
      { iss: TEST_ISSUER, sub: "user_cache", exp: Math.floor(base / 1000) + 600 },
    );
    await expect(verifyJwt(unknown, options)).rejects.toBeInstanceOf(HttpError);
    expect(jwks.fetchCount()).toBe(1);

    await expect(
      verifyJwt(unknown, { ...options, now: base + 61_000 }),
    ).rejects.toBeInstanceOf(HttpError);
    expect(jwks.fetchCount()).toBe(2);

    await verifyJwt(valid, { ...options, now: base + 61_000 });
    expect(jwks.fetchCount()).toBe(2);

    await verifyJwt(valid, { ...options, now: base + 12 * 60_000 });
    expect(jwks.fetchCount()).toBe(3);
  });
});
