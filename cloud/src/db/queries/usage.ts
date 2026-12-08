import { dayKey } from "../../limits";
import { SQL } from "../sql";

export interface UsageDelta {
  readonly writes?: number;
  readonly messages?: number;
  readonly rooms?: number;
}

/**
 * Daily quota counters. `statement` is appended to the same D1 batch as the
 * write it accounts for, so counting costs no extra round trip.
 */
export class UsageQueries {
  constructor(
    private readonly db: D1Database,
    private readonly userId: string,
  ) {}

  statement(now: number, delta: UsageDelta = {}): D1PreparedStatement {
    return this.db
      .prepare(SQL.usageBump.sql)
      .bind(
        this.userId,
        dayKey(now),
        delta.writes ?? 0,
        delta.messages ?? 0,
        delta.rooms ?? 0,
      );
  }

  /** Counts one authenticated request outside a larger write batch. */
  async bump(now: number, delta: UsageDelta = {}): Promise<void> {
    await this.statement(now, delta).run();
  }
}
