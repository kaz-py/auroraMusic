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
          SESSION_SIGNING_KEY:
            "aurora-test-session-signing-key-at-least-32-bytes-long",
          DISCORD_CLIENT_ID: "123456789012345678",
          DISCORD_API_BASE: "https://discord.test/api",
        },
      },
    }),
  ],
  test: {
    setupFiles: ["./test/setup.ts"],
  },
});
