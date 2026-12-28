import {
  hashToken,
  randomSessionId,
  randomToken,
  SESSION_REFRESH_TTL_MS,
} from "../../auth/session";
import { SQL } from "../sql";
import { changesOf } from "../shared";
import type { SessionRow } from "../types";

export interface IssuedRefresh {
  readonly id: string;
  readonly token: string;
  readonly expiresAt: number;
}

/**
 * Rotating refresh-token store. Every exchange replaces the token and marks
 * the previous row; a later use of the old token signals theft and revokes the
 * whole chain.
 */
export class SessionsDb {
  constructor(private readonly db: D1Database) {}

  async findByToken(token: string): Promise<SessionRow | null> {
    return await this.db
      .prepare(SQL.sessionByHash.sql)
      .bind(await hashToken(token))
      .first<SessionRow>();
  }

  async create(
    userId: string,
    deviceLabel: string,
    now: number,
    rotatedFrom: string | null = null,
  ): Promise<IssuedRefresh> {
    const id = randomSessionId();
    const token = randomToken();
    const expiresAt = now + SESSION_REFRESH_TTL_MS;
    await this.db.batch([
      this.db
        .prepare(SQL.sessionInsert.sql)
        .bind(id, userId, await hashToken(token), deviceLabel, now, expiresAt, rotatedFrom),
      this.db.prepare(SQL.sessionTrim.sql).bind(userId),
    ]);
    return { id, token, expiresAt };
  }

  /**
   * Marks [previous] as rotated and issues a new token. The batch is atomic:
   * a crash cannot leave a used token active without its replacement.
   */
  async rotate(previous: SessionRow, now: number): Promise<IssuedRefresh | null> {
    const id = randomSessionId();
    const token = randomToken();
    const expiresAt = now + SESSION_REFRESH_TTL_MS;
    const results = await this.db.batch([
      this.db
        .prepare(SQL.sessionRotateMark.sql)
        .bind(now, previous.id, previous.user_id),
      this.db
        .prepare(SQL.sessionInsert.sql)
        .bind(
          id,
          previous.user_id,
          await hashToken(token),
          previous.device_label,
          now,
          expiresAt,
          previous.id,
        ),
      this.db.prepare(SQL.sessionTrim.sql).bind(previous.user_id),
    ]);
    if (changesOf(results[0]) === 0) return null;
    return { id, token, expiresAt };
  }

  async deleteById(id: string, userId: string): Promise<void> {
    await this.db
      .prepare(SQL.sessionDeleteById.sql)
      .bind(id, userId)
      .run();
  }

  async revokeByToken(token: string): Promise<void> {
    await this.db
      .prepare(SQL.sessionDeleteByHash.sql)
      .bind(await hashToken(token))
      .run();
  }

  async revokeAll(userId: string): Promise<void> {
    await this.db.prepare(SQL.sessionDeleteAll.sql).bind(userId).run();
  }
}
