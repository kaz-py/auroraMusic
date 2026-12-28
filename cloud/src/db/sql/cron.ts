import { maintenance, type QueryDef } from "../defs";

export const cronQueries = {
  usageDailyExpired: maintenance(
    `DELETE FROM usage_daily WHERE day < ?`,
    "Daily counters are kept for 7 days.",
    "usage_daily",
  ),
} satisfies Record<string, QueryDef>;
