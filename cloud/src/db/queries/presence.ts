import { SQL } from "../sql";
import type { UsageQueries } from "./usage";

export class PresenceDb {
  constructor(
    private readonly db: D1Database,
    readonly userId: string,
    private readonly usage: UsageQueries,
  ) {}

  async upsert(
    status: string,
    track: string | null,
    now: number,
  ): Promise<void> {
    await this.db.batch([
      this.db
        .prepare(SQL.presenceUpsert.sql)
        .bind(this.userId, status, track, now),
      this.usage.statement(now),
    ]);
  }
}
