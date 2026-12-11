import { badRequest, conflict, notFound } from "../../http";
import { SQL } from "../sql";
import {
  changesOf,
  isForeignKeyViolation,
  isUniqueViolation,
} from "../shared";
import type { FriendRow, PendingRequestRow } from "../types";
import type { ProfilesDb } from "./profiles";
import type { UsageQueries } from "./usage";

export type RequestStatus = "accepted" | "declined";

export class FriendsDb {
  constructor(
    private readonly db: D1Database,
    readonly userId: string,
    private readonly usage: UsageQueries,
    private readonly profiles: ProfilesDb,
  ) {}

  async list(): Promise<FriendRow[]> {
    const result = await this.db
      .prepare(SQL.friendList.sql)
      .bind(this.userId, this.userId, this.userId)
      .all<FriendRow>();
    return result.results;
  }

  async pending(): Promise<PendingRequestRow[]> {
    const result = await this.db
      .prepare(SQL.friendRequestPending.sql)
      .bind(this.userId, this.userId, this.userId)
      .all<PendingRequestRow>();
    return result.results;
  }

  async request(
    username: string,
    now: number,
  ): Promise<{ id: string; toId: string }> {
    await this.profiles.require();
    const target = await this.profiles.findByUsername(username);
    if (target === null) throw notFound("user_not_found");
    if (target.user_id === this.userId) throw badRequest("cannot_friend_self");
    const id = crypto.randomUUID();
    try {
      await this.db.batch([
        // Whoever declined may ask again; the one who was declined may not.
        this.db
          .prepare(SQL.friendRequestClearDeclined.sql)
          .bind(target.user_id, this.userId),
        this.db
          .prepare(SQL.friendRequestInsert.sql)
          .bind(id, this.userId, target.user_id, now),
        this.usage.statement(now),
      ]);
    } catch (error) {
      if (isUniqueViolation(error)) throw conflict("request_exists");
      if (isForeignKeyViolation(error)) throw conflict("profile_required");
      throw error;
    }
    return { id, toId: target.user_id };
  }

  async respond(
    requestId: string,
    status: RequestStatus,
    now: number,
  ): Promise<void> {
    await this.profiles.require();
    const results = await this.db.batch([
      this.db
        .prepare(SQL.friendRequestRespond.sql)
        .bind(status, requestId, this.userId),
      this.usage.statement(now),
    ]);
    if (changesOf(results[0]) === 0) throw notFound("request_not_found");
  }

  async removeRequest(requestId: string, now: number): Promise<void> {
    await this.profiles.require();
    const results = await this.db.batch([
      this.db
        .prepare(SQL.friendRequestDelete.sql)
        .bind(requestId, this.userId, this.userId),
      this.usage.statement(now),
    ]);
    if (changesOf(results[0]) === 0) throw notFound("request_not_found");
  }

  async removeFriend(otherId: string, now: number): Promise<void> {
    await this.profiles.require();
    const results = await this.db.batch([
      this.db
        .prepare(SQL.friendshipDelete.sql)
        .bind(this.userId, otherId, otherId, this.userId),
      this.usage.statement(now),
    ]);
    if (changesOf(results[0]) === 0) throw notFound("not_friends");
  }
}
