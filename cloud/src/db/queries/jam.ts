import {
  conflict,
  notFound,
  tooManyRequests,
} from "../../http";
import {
  dailyLimit,
  dayKey,
  JAM_ROOM_TTL_MS,
  MAX_JAM_MEMBERS,
  ROOMS_PER_HOUR,
} from "../../limits";
import { generateRoomCode } from "../../jam/code";
import { SQL } from "../sql";
import {
  changesOf,
  isUniqueViolation,
} from "../shared";
import type { JamRoomRow } from "../types";
import type { ProfilesDb } from "./profiles";
import type { UsageQueries } from "./usage";

const CODE_ATTEMPTS = 5;
const HOUR_MS = 60 * 60_000;

export class JamDb {
  constructor(
    private readonly db: D1Database,
    readonly userId: string,
    private readonly usage: UsageQueries,
    private readonly profiles: ProfilesDb,
  ) {}

  async get(code: string): Promise<JamRoomRow | null> {
    return await this.db
      .prepare(SQL.jamRoomGet.sql)
      .bind(code)
      .first<JamRoomRow>();
  }

  async create(now: number): Promise<{ code: string; expiresAt: number }> {
    await this.profiles.require();
    const recent = await this.db
      .prepare(SQL.jamRecentRoomCount.sql)
      .bind(this.userId, now - HOUR_MS)
      .first<{ n: number }>();
    if ((recent?.n ?? 0) >= ROOMS_PER_HOUR) {
      throw tooManyRequests("rooms_hourly", HOUR_MS / 1000);
    }
    const expiresAt = now + JAM_ROOM_TTL_MS;
    const day = dayKey(now);
    for (let attempt = 0; attempt < CODE_ATTEMPTS; attempt += 1) {
      const code = generateRoomCode();
      try {
        const results = await this.db.batch([
          this.db
            .prepare(SQL.jamRoomCreate.sql)
            .bind(
              code,
              this.userId,
              now,
              expiresAt,
              MAX_JAM_MEMBERS,
              this.userId,
              now - HOUR_MS,
              this.userId,
              day,
            ),
          this.db
            .prepare(SQL.jamMemberEnsure.sql)
            .bind(code, this.userId, now, code, now),
          this.usage.statement(now, { rooms: 1 }),
        ]);
        if (changesOf(results[0]) === 0) {
          if (changesOf(results[2]) === 0) throw dailyLimit("rooms", now);
          throw tooManyRequests("rooms_hourly", HOUR_MS / 1000);
        }
        return { code, expiresAt };
      } catch (error) {
        if (isUniqueViolation(error)) continue;
        throw error;
      }
    }
    throw tooManyRequests("rooms_hourly", HOUR_MS / 1000);
  }

  static async transfer(db: D1Database, code: string, host: string, next: string, now: number): Promise<boolean> {
    const result = await db.prepare(SQL.jamRoomTransfer.sql).bind(next, code, host, now).run();
    return changesOf(result) === 1;
  }

  async join(code: string, now: number): Promise<JamRoomRow> {
    await this.profiles.require();
    const room = await this.get(code);
    if (room === null) throw notFound("room_not_found");
    if (room.expires_at <= now) throw conflict("room_expired");
    const existing = await this.db
      .prepare(SQL.jamMemberExists.sql)
      .bind(code, this.userId)
      .first<{ ok: number }>();
    if (existing !== null) return room;
    const count = await this.db
      .prepare(SQL.jamMemberCount.sql)
      .bind(code)
      .first<{ n: number }>();
    if ((count?.n ?? 0) >= room.max_members) throw conflict("room_full");
    const results = await this.db.batch([
      this.db
        .prepare(SQL.jamMemberEnsure.sql)
        .bind(code, this.userId, now, code, now),
      this.usage.statement(now),
    ]);
    if (changesOf(results[0]) === 0) throw conflict("room_expired");
    return room;
  }
}
