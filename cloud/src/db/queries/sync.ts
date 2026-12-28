import { conflict, HttpError } from "../../http";
import { dailyLimit, dayKey } from "../../limits";
import { SQL } from "../sql";
import { changesOf, firstRow } from "../shared";
import type { SnapshotDataRow, SnapshotMetaRow } from "../types";
import type { ProfilesDb } from "./profiles";
import type { UsageQueries } from "./usage";

export interface SnapshotWriteResult {
  version: number;
}

/**
 * One owner-scoped row per user. The write moves the current snapshot into the
 * `prev_*` columns so a bad upload can be restored with one statement.
 */
export class SyncDb {
  constructor(
    private readonly db: D1Database,
    readonly userId: string,
    private readonly usage: UsageQueries,
    private readonly profiles: ProfilesDb,
  ) {}

  async meta(): Promise<SnapshotMetaRow | null> {
    return await this.db
      .prepare(SQL.syncSnapshotMeta.sql)
      .bind(this.userId)
      .first<SnapshotMetaRow>();
  }

  async get(): Promise<SnapshotDataRow | null> {
    return await this.db
      .prepare(SQL.syncSnapshotData.sql)
      .bind(this.userId)
      .first<SnapshotDataRow>();
  }

  async put(
    expectedVersion: number,
    data: ArrayBuffer,
    size: number,
    deviceId: string,
    now: number,
  ): Promise<SnapshotWriteResult> {
    if (!(await this.profiles.exists())) throw conflict("profile_required");
    const day = dayKey(now);
    const statement =
      expectedVersion === 0
        ? this.db
            .prepare(SQL.syncSnapshotInsert.sql)
            .bind(this.userId, data, size, now, deviceId, 0, day)
        : this.db
            .prepare(SQL.syncSnapshotUpdate.sql)
            .bind(
              this.userId,
              data,
              size,
              now,
              deviceId,
              expectedVersion,
              day,
            );
    const results = await this.db.batch([
      statement,
      this.usage.statement(now, { writes: 1 }),
    ]);
    const written = firstRow<{ version: number }>(results[0]);
    if (written !== null) return { version: written.version };
    if (changesOf(results[1]) === 0) throw dailyLimit("sync", now);
    const current = await this.meta();
    throw new HttpError(412, "version_mismatch", {
      details: { version: current?.version ?? 0 },
    });
  }

  async restorePrevious(deviceId: string, now: number): Promise<SnapshotWriteResult> {
    const day = dayKey(now);
    const results = await this.db.batch([
      this.db
        .prepare(SQL.syncSnapshotRestore.sql)
        .bind(this.userId, now, deviceId, day),
      this.usage.statement(now, { writes: 1 }),
    ]);
    const written = firstRow<{ version: number }>(results[0]);
    if (written !== null) return { version: written.version };
    if (changesOf(results[1]) === 0) throw dailyLimit("sync", now);
    throw conflict("no_previous_snapshot");
  }
}
