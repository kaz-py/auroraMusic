import type { Env } from "./env";
import { runCleanup } from "./db/maintenance";

/**
 * Cron Trigger entry point (`0 4 * * *`). Kept separate from the router so the
 * cleanup batch can be tested without scheduling a real event.
 */
export async function runScheduled(
  env: Env,
  now: number = Date.now(),
): Promise<void> {
  await runCleanup(env.DB, now);
}
