import {
  cloudflareTest,
  readD1Migrations,
} from "@cloudflare/vitest-pool-workers";
import { defineConfig } from "vitest/config";

const migrations = await readD1Migrations("./migrations");

export default defineConfig({
  plugins: [
    cloudflareTest({
      main: "./src/index.ts",
      miniflare: {
        compatibilityDate: "2026-08-01",
        d1Databases: ["DB"],
        durableObjects: {
          JAM_ROOM: { className: "JamRoom", useSQLite: true },
        },
        bindings: {
          TEST_MIGRATIONS: migrations,
          CLERK_ISSUER: "https://clerk.test",
          CLERK_JWKS_URL: "https://clerk.test/.well-known/jwks.json",
        },
      },
    }),
  ],
  test: {
    setupFiles: ["./test/setup.ts"],
  },
});
