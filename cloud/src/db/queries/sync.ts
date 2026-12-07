import { conflict } from "../../http";
import { dailyLimit, dayKey } from "../../limits";
import { SQL } from "../sql";
import { changesOf, firstRow } from "../shared";
import type { SyncItemInput } from "../../validation";
import type { SyncItemRow } from "../types";
import type { ProfilesDb } from "./profiles";
import type { UsageQueries } from "./usage";

interface SyncPushResult {
  accepted: number;
  seq: number;
}

interface SerializedSyncItem {
  kind: string;
  item_id: string;
  payload: string;
  updated_at: number;
  device_id: string;
  deleted: 0 | 1;
}

export class SyncDb {
  constructor(
    private readonly db: D1Database,
    readonly userId: string,
    private readonly usage: UsageQueries,
    private readonly profiles: ProfilesDb,
  ) {}

  async peekSeq(): Promise<number> {
    const row = await this.db
      .prepare(SQL.syncSeqGet.sql)
      .bind(this.userId)
      .first<{ seq: number }>();
    return row?.seq ?? 0;
  }

  async pull(since: number, limit: number): Promise<SyncItemRow[]> {
    const result = await this.db
      .prepare(SQL.syncPull.sql)
      .bind(this.userId, since, limit)
      .all<SyncItemRow>();
    return result.results;
  }

  async push(items: readonly SyncItemInput[], now: number): Promise<SyncPushResult> {
    if (!(await this.profiles.exists())) throw conflict("profile_required");
    const serialized: SerializedSyncItem[] = items.map((item) => ({
      kind: item.kind,
      item_id: item.itemId,
      payload: item.payloadText,
      updated_at: item.updatedAt,
      device_id: item.deviceId,
      deleted: item.deleted ? 1 : 0,
    }));
    const day = dayKey(now);
    const results = await this.db.batch([
      this.db.prepare(SQL.syncSeqEnsure.sql).bind(this.userId),
      this.db
        .prepare(SQL.syncSeqBump.sql)
        .bind(items.length, this.userId, day),
      this.db
        .prepare(SQL.syncBulkInsert.sql)
        .bind(this.userId, items.length, JSON.stringify(serialized), day),
      this.usage.statement(now, { writes: 1 }),
      this.db
        .prepare(SQL.syncTrimFavorites.sql)
        .bind(this.userId),
      this.db
        .prepare(SQL.syncTrimPlaylists.sql)
        .bind(this.userId),
      this.db
        .prepare(SQL.syncTrimHistory.sql)
        .bind(this.userId),
    ]);
    if (changesOf(results[3]) === 0) throw dailyLimit("sync", now);
    const bumped = firstRow<{ seq: number }>(results[1]);
    return {
      accepted: changesOf(results[2]),
      seq: bumped?.seq ?? 0,
    };
  }
}
