import { env, SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";

describe("toolchain", () => {
  it("applies the initial migration", async () => {
    const row = await env.DB.prepare(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'profiles'",
    ).first();
    expect(row).toBeTruthy();
  });

  it("serves health without authentication", async () => {
    const response = await SELF.fetch("https://aurora.test/health");
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true });
  });
});
