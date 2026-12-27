import { forbidden } from "../../http";
import { dailyLimit, dayKey } from "../../limits";
import { areFriends } from "../checks";
import { SQL } from "../sql";
import { changesOf } from "../shared";
import type { MessageRow } from "../types";
import type { UsageQueries } from "./usage";

export class MessagesDb {
  constructor(
    private readonly db: D1Database,
    readonly userId: string,
    private readonly usage: UsageQueries,
  ) {}

  async recent(limit: number, now: number): Promise<MessageRow[]> {
    const result = await this.db.prepare(SQL.messageRecent.sql)
      .bind(this.userId, now, limit)
      .all<MessageRow>();
    return result.results;
  }

  async list(
    friendId: string,
    before: number,
    limit: number,
    now: number,
    beforeId: string | null = null,
  ): Promise<MessageRow[]> {
    if (!(await areFriends(this.db, this.userId, friendId))) {
      throw forbidden("not_friends");
    }
    const result = await this.db
      .prepare(SQL.messageList.sql)
      .bind(
        this.userId,
        friendId,
        friendId,
        this.userId,
        this.userId,
        friendId,
        friendId,
        this.userId,
        now,
        before,
        before,
        before,
        beforeId,
        limit,
      )
      .all<MessageRow>();
    return result.results;
  }

  async send(
    friendId: string,
    kind: string,
    body: string,
    now: number,
    expiresAt: number,
  ): Promise<string> {
    const id = crypto.randomUUID();
    const results = await this.db.batch([
      this.db
        .prepare(SQL.messageInsert.sql)
        .bind(
          id,
          this.userId,
          friendId,
          kind,
          body,
          now,
          expiresAt,
          this.userId,
          friendId,
          friendId,
          this.userId,
          this.userId,
          dayKey(now),
        ),
      this.usage.statement(now, { messages: 1 }),
    ]);
    if (changesOf(results[1]) === 0) throw dailyLimit("messages", now);
    if (changesOf(results[0]) === 0) throw forbidden("not_friends");
    return id;
  }
}
