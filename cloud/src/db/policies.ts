/**
 * Policy registry for the emulated row-level security. Route handlers never
 * receive a raw D1 handle; `ScopedDb` only exposes named queries whose SQL is
 * bound to the caller or gated by one of the checks in `checks.ts`.
 *
 * `friendships` is intentionally absent: an accepted `friend_requests` row is
 * the friendship, so there is no second table to keep in sync.
 */
export interface TablePolicy {
  readonly read: string;
  readonly insert: string;
  readonly update: string;
  readonly delete: string;
}

export const TABLE_POLICIES = {
  profiles: {
    read: "Own row; id, username and avatar_url are public for user search.",
    insert: "Own user_id only, through PUT /me.",
    update: "Own user_id only, through PUT /me.",
    delete: "No route; removed when the Discord account is deleted.",
  },
  friend_requests: {
    read: "Only the sender or the recipient.",
    insert: "Sender is the authenticated user, status is pending, recipient exists.",
    update: "Only the recipient, only pending -> accepted/declined.",
    delete: "Either participant (cancel, decline or unfriend).",
  },
  friend_messages: {
    read: "Only the two participants, and only while they are accepted friends.",
    insert: "Sender is the authenticated user and the two users are accepted friends.",
    update: "No route: messages are immutable.",
    delete: "Expiry cron only.",
  },
  presence: {
    read: "Friends of the owner, through GET /friends.",
    insert: "Own user_id only.",
    update: "Own user_id only.",
    delete: "Expiry cron only.",
  },
  sync_items: {
    read: "Own user_id only.",
    insert: "Own user_id only.",
    update: "Own user_id only.",
    delete: "Own user_id only, or the retention cron for tombstones.",
  },
  sync_seq: {
    read: "Own user_id only.",
    insert: "Own user_id only.",
    update: "Own user_id only.",
    delete: "No route; removed with the profile.",
  },
  jam_rooms: {
    read: "Anyone who knows the code (the code is the capability).",
    insert: "Host is the authenticated user.",
    update: "No route: rooms are immutable after creation.",
    delete: "Host close route or the expiry cron.",
  },
  jam_members: {
    read: "Members of the same room (by code).",
    insert: "Self, with a known room code that has not expired.",
    update: "No route.",
    delete: "Self, host kick, or room expiry cascade.",
  },
  sessions: {
    read: "Own user_id only; token lookup goes through the sessionToken hash check.",
    insert: "Own user_id only, after a verified Discord sign-in.",
    update: "Own user_id only, when rotating a refresh token.",
    delete: "Owner sign-out, replay revocation, oldest-session eviction or the expiry cron.",
  },
  usage_daily: {
    read: "Server-side quota checks only.",
    insert: "Server-side quota counters only.",
    update: "Server-side quota counters only.",
    delete: "Retention cron only.",
  },
} as const satisfies Record<string, TablePolicy>;

export type TableName = keyof typeof TABLE_POLICIES;
