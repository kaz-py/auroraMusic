import type { Env } from "../env";
import { FriendsDb } from "./queries/friends";
import { JamDb } from "./queries/jam";
import { MessagesDb } from "./queries/messages";
import { PresenceDb } from "./queries/presence";
import { ProfilesDb } from "./queries/profiles";
import { SyncDb } from "./queries/sync";
import { UsageQueries } from "./queries/usage";

/**
 * The only database surface a route handler receives. Every method is bound
 * to `userId` internally (or calls a named check), so a handler cannot read or
 * write another user's rows even when an id is supplied in the request.
 */
export class ScopedDb {
  readonly profiles: ProfilesDb;
  readonly friends: FriendsDb;
  readonly messages: MessagesDb;
  readonly presence: PresenceDb;
  readonly sync: SyncDb;
  readonly jam: JamDb;
  readonly usage: UsageQueries;

  constructor(db: D1Database, readonly userId: string) {
    const usage = new UsageQueries(db, userId);
    this.usage = usage;
    this.profiles = new ProfilesDb(db, userId, usage);
    this.friends = new FriendsDb(db, userId, usage, this.profiles);
    this.messages = new MessagesDb(db, userId, usage);
    this.presence = new PresenceDb(db, userId, usage);
    this.sync = new SyncDb(db, userId, usage, this.profiles);
    this.jam = new JamDb(db, userId, usage, this.profiles);
  }
}

export function createScopedDb(env: Env, userId: string): ScopedDb {
  return new ScopedDb(env.DB, userId);
}
