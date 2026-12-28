import { conflict, notFound } from "../../http";
import { SQL } from "../sql";
import {
  changesOf,
  escapeLikePrefix,
  isForeignKeyViolation,
  isUniqueViolation,
} from "../shared";
import type { ProfileRow, PublicProfileRow } from "../types";
import type { UsageQueries } from "./usage";

export class ProfilesDb {
  constructor(
    private readonly db: D1Database,
    readonly userId: string,
    private readonly usage: UsageQueries,
  ) {}

  async get(): Promise<ProfileRow | null> {
    return await this.db
      .prepare(SQL.profileGet.sql)
      .bind(this.userId)
      .first<ProfileRow>();
  }

  async require(): Promise<ProfileRow> {
    const profile = await this.get();
    if (profile === null) throw conflict("profile_required");
    return profile;
  }

  async exists(): Promise<boolean> {
    const row = await this.db
      .prepare(SQL.profileExists.sql)
      .bind(this.userId)
      .first<{ ok: number }>();
    return row !== null;
  }

  async findByUsername(username: string): Promise<PublicProfileRow | null> {
    return await this.db
      .prepare(SQL.profilePublicByUsername.sql)
      .bind(username)
      .first<PublicProfileRow>();
  }

  async search(prefix: string, limit: number): Promise<PublicProfileRow[]> {
    const result = await this.db
      .prepare(SQL.profileSearch.sql)
      .bind(`${escapeLikePrefix(prefix)}%`, this.userId, limit)
      .all<PublicProfileRow>();
    return result.results;
  }

  async upsert(
    username: string,
    avatarUrl: string | null,
    now: number,
  ): Promise<ProfileRow> {
    try {
      const results = await this.db.batch([
        this.db
          .prepare(SQL.profileUpsert.sql)
          .bind(this.userId, username, avatarUrl, now),
        this.usage.statement(now),
      ]);
      if (changesOf(results[0]) === 0) throw notFound("profile_not_saved");
    } catch (error) {
      if (isUniqueViolation(error)) throw conflict("username_taken");
      if (isForeignKeyViolation(error)) throw conflict("profile_required");
      throw error;
    }
    return {
      user_id: this.userId,
      username,
      avatar_url: avatarUrl,
      updated_at: now,
    };
  }
}
