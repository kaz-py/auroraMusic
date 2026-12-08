import { profileQueries } from "./profile";
import { friendQueries } from "./friends";
import { messageQueries } from "./messages";
import { presenceQueries } from "./presence";
import { syncQueries } from "./sync";
import { jamQueries } from "./jam";
import { usageQueries } from "./usage";
import { cronQueries } from "./cron";
import { sessionQueries } from "./sessions";

/** Single registry imported by the isolation test. */
export const SQL = {
  ...profileQueries,
  ...friendQueries,
  ...messageQueries,
  ...presenceQueries,
  ...syncQueries,
  ...jamQueries,
  ...usageQueries,
  ...cronQueries,
  ...sessionQueries,
};

export type SqlName = keyof typeof SQL;
