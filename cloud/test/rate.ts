import type { RateLimitBinding } from "../src/env";
import { setRateLimitersForTests } from "../src/limits";

export function resetRateLimiters(): void {
  setRateLimitersForTests(null);
}

export function fixedLimiter(success: boolean): RateLimitBinding {
  return {
    limit: async () => ({ success }),
  };
}
