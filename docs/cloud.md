# Cloud backend (`cloud/`)

Cloudflare Workers + D1 + one Durable Object. It stores no passwords. Sign-in is
Discord OAuth 2.0 (Authorization Code + PKCE, public client); the Worker reads
the Discord profile once and then issues its own session tokens. This document
describes the HTTP/WS contract the Flutter client implements.

## Layout

```
cloud/
  migrations/0001_init.sql   base D1 schema, CHECK constraints and FKs
  migrations/0002_sessions.sql  rotating refresh sessions
  migrations/0003_sync_snapshots.sql  one versioned sync file per user
  src/index.ts               Worker entry: auth routes + API routes + cron
  src/router.ts              path matching, auth gate, per-user rate limit
  src/auth/                  Discord call, HS256 session tokens, token hashing
  src/db/                    the only place with SQL
    scoped_db.ts             ScopedDb handed to every route handler
    policies.ts              table -> emulated RLS rules
    sql/                     named, tagged prepared statements
    queries/                 owner-scoped query classes
    room_state.ts            raw helpers used only by the Jam Durable Object
  src/routes/<area>.ts       one module per API area
  src/jam/room.ts            JamRoom Durable Object (WebRTC signaling relay)
  src/limits.ts              every quota, TTL and rate-limit constant
  src/validation.ts          strict field validation and payload caps
  src/cron.ts                daily cleanup
  test/                      Vitest inside workerd (Miniflare D1/DO)
```

## Setup and deploy

Requirements: Node 26+, npm 11+.

```sh
npm ci
npm test                 # Vitest + local D1/Durable Object
npx tsc --noEmit
npx wrangler deploy --dry-run --outdir /tmp/aurora-cloud-dry
```

To deploy for real:

1. Create a D1 database: `npx wrangler d1 create aurora`.
2. Put its id in `wrangler.toml` (`[[d1_databases]] database_id`).
3. Set `DISCORD_API_BASE` if you need a proxy; the default is
   `https://discord.com/api`.
4. Put the Discord Application ID in `[vars] DISCORD_CLIENT_ID`. Sign-in fails
   closed with `500` while it is empty.
5. Store the session signing secret (at least 32 random bytes):
   `npx wrangler secret put SESSION_SIGNING_KEY`.
6. Apply the schema, including the sessions and snapshot migrations:
   `npm run db:migrate:remote`.
7. Create the Discord application described below and configure the client id
   in the Flutter build.
8. `npm run deploy`.

### Discord application

In the Discord Developer Portal create an application (or reuse the Rich
Presence one) and open **OAuth2**:

1. Enable **Public Client** (no client secret is used anywhere).
2. Add redirects `http://127.0.0.1:53682/callback` and
   `aurora://auth-callback`.
3. Copy the Application ID; the Flutter build receives it as
   `--dart-define=AURORA_DISCORD_CLIENT_ID=...`.
4. The app only asks for the `identify` scope.

The Flutter client also receives the Worker origin as
`--dart-define=AURORA_CLOUD_URL=https://...`. The loopback port can be changed
with `--dart-define=AURORA_DISCORD_LOOPBACK_PORT=...`, but Discord must contain
that exact redirect URI.

`wrangler.toml` contains placeholders only: no account ids, real database ids,
cookies or secrets. Never commit those.

## Authentication

Discord authorization:

1. The app opens
   `https://discord.com/oauth2/authorize?response_type=code&client_id=...&scope=identify&redirect_uri=...&state=...&code_challenge=...&code_challenge_method=S256`.
2. Desktop receives `code` on `http://127.0.0.1:<port>/callback`; Android on
   `aurora://auth-callback`. The app validates `state`.
3. The app exchanges the code at `https://discord.com/api/oauth2/token`
   (`application/x-www-form-urlencoded`: `grant_type=authorization_code`,
   `code`, `redirect_uri`, `client_id`, `code_verifier`). No client secret.
4. The app sends the Discord access token once to `POST /v1/auth/discord`
   (JSON `{access_token, device_label?}`).

The Worker calls `GET https://discord.com/api/oauth2/@me`, rejects non-200 and
requires `application.id === DISCORD_CLIENT_ID`, the `identify` scope and an
`expires` timestamp in the future. This prevents a token minted for another
Discord application from signing in as that user. It then upserts the profile
(`user_id = discord:<id>`, `username = global_name ?? username` sanitized to the
profile rules, avatar URL from the Discord CDN) and returns its own session:

```json
{
  "access_token": "<JWT>",
  "refresh_token": "<opaque>",
  "token_type": "Bearer",
  "expires_in": 3600,
  "user": {"id": "discord:...", "username": "...", "avatar_url": "..."}
}
```

* Access tokens are HS256 JWTs (`alg: HS256`, header `typ: at+jwt`) signed with
  the `SESSION_SIGNING_KEY` secret. Claims: `iss` (constant), `sub`, `iat`,
  `exp` (+1 h) and `typ: aurora-access`. Verification accepts HS256 only and
  checks `typ`, `iss`, `exp`/`nbf` with 60 s skew.
* Refresh tokens are 32 random bytes (base64url). Only their SHA-256 hash is
  stored in `sessions` (`device_label`, `created_at`, `expires_at` +90 days,
  `rotated_from`, `rotated_at`). `POST /v1/auth/refresh` rotates on every use;
  reusing an already rotated token revokes every session of that user.
* `POST /v1/auth/logout` revokes the refresh token. `POST /v1/auth/refresh` and
  `/v1/auth/logout` are public too, throttled per IP by `RATE_UNAUTH`; all three
  count in `usage_daily`. A user keeps at most 10 active sessions; the oldest is
  evicted. The daily cron deletes expired sessions.
* The Discord access token is discarded by both sides after `/v1/auth/discord`;
  it is never stored or logged.
* Every other HTTP route requires `Authorization: Bearer <Aurora access JWT>`.
* The Jam WebSocket accepts the same token in `?token=` or as one of the
  `Sec-WebSocket-Protocol` values (a comma-separated list; the JWT is the value
  with two dots). Prefer the header in production because URLs can end up in
  access logs. `sub` is the user id used everywhere in the database.

The Worker creates the profile during `/v1/auth/discord`, so the client does not
need an extra `PUT /me`; `PUT /me` remains available to edit it.

## API

Most request and response bodies are JSON, and unknown body fields are
rejected. JSON bodies are capped at 64 KiB. `GET/PUT /sync/snapshot` use an
`application/gzip` body (up to 1 MiB); every other `POST`/`PUT` requires
`Content-Type: application/json`.

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/health` | liveness, no auth |
| POST | `/v1/auth/discord` | Discord token → Aurora session (public) |
| POST | `/v1/auth/refresh` | rotate the refresh token (public) |
| POST | `/v1/auth/logout` | revoke the refresh token (public) |
| GET | `/me` | own profile (`404 profile_required` if absent) |
| PUT | `/me` | upsert `{username, avatar_url?}` |
| GET | `/users/search?q=` | username prefix, min 3 chars, max 20, public fields |
| GET | `/friends` | accepted friends with fresh presence |
| POST | `/friends/requests` | `{username}`, creates a pending request |
| POST | `/friends/requests/:id/accept` | recipient only |
| POST | `/friends/requests/:id/decline` | recipient only |
| DELETE | `/friends/requests/:id` | either participant (cancel/decline/unfriend) |
| DELETE | `/friends/:userId` | either side removes an accepted friendship |
| GET | `/messages/:friendId?before=&limit=` | ≤50, newest first |
| POST | `/messages/:friendId` | `{kind, body}`; `body` is a string |
| PUT | `/presence` | `{status, track?}`; TTL 5 min |
| GET | `/sync/snapshot` | own gzip snapshot + version headers, `204` if none |
| PUT | `/sync/snapshot` | gzip body, `If-Match: <version>` |
| POST | `/sync/snapshot/restore-previous` | swap current and previous snapshot |
| POST | `/jam/rooms` | creates a room, returns `{code}` |
| GET | `/jam/rooms/:code/ws` | WebSocket upgrade |

`GET /messages` returns messages in both directions. `before` is the
`created_at` (epoch milliseconds) of the oldest row the client already has.
`limit` defaults to 50 and cannot exceed it.

Message `kind` is `text`, `track`, `playlist` or `jam`. The `body` is always a
string: plain text, a JSON-encoded track/playlist, or a 6-character Jam code.
Messages expire after 30 days; Jam invites after 2 hours.

Presence status is `online`, `away`, `busy` or `offline`. `track` may contain
only `title`, `artist` and `artworkUrl` (HTTPS, ≤512 chars). Presence is only
shown in `GET /friends` while younger than 5 minutes.

### Sync

The server keeps one gzip file per user (`sync_snapshots`), not one row per
library item. It never decodes the file; the client owns the format and the
merge rules. Tag `format: 1` means:

```json
{
  "format": 1,
  "items": {
    "favorites:<track-id>": {
      "kind": "favorites|playlists|history|taste|vetoes|settings",
      "id": "<item-id>",
      "payload": {},
      "updatedAt": 1730000000000,
      "deviceId": "device-a",
      "deleted": false
    }
  }
}
```

* `GET /sync/snapshot` returns `204` when the user has no snapshot, or `200`
  with `Content-Type: application/gzip` and the metadata headers
  `ETag`/`X-Snapshot-Version`, `X-Snapshot-Updated-At` and
  `X-Snapshot-Device-Id`. `If-None-Match: <version>` returns `304` without
  sending the body.
* `PUT /sync/snapshot` requires `Content-Type: application/gzip`, an
  `If-Match: <version>` header (`0` for the first upload) and an optional
  `X-Device-Id`. It stores the new file with version + 1 and returns
  `{version, updatedAt, deviceId}`. A stale version returns `412` with
  `{error: "version_mismatch", version}`; the client re-downloads, merges and
  retries.
* The previous file is kept in `prev_*`. `POST
  /sync/snapshot/restore-previous` swaps both (version + 1), for a corrupted
  upload.
* The body cap is 1 MiB, checked against `Content-Length` and while streaming.
  One `PUT` writes one snapshot row; the owner predicate makes another user's
  snapshot unreachable.
* Last-write-wins by `updatedAt`, then the larger `deviceId` on a tie. The
  client merges favorites, playlists, the newest 500 history entries, taste,
  DJ vetoes and settings. Tombstones (`deleted: true`) are kept 90 days, then
  dropped during a merge.

## Emulated row-level security

Route handlers never receive a raw `D1Database`. After authentication the
router builds `ScopedDb(userId)` (`src/db/scoped_db.ts`), which exposes only
named methods. Every statement is bound to `user_id`/`from_id`/`host_id`, or
explicitly gated by a named check:

* `areFriends(a, b)` — an accepted `friend_requests` row links both users.
* `jamCode(code)` — the random room code is the capability.
* `roomMember(code, userId)` — the user joined that room.

`src/db/policies.ts` describes the isolation rule of every table. There is
no `friendships` table: an accepted request **is** the friendship, so accepting
and unfriending are one-row operations. `friend_requests` has a unique index on
the unordered pair `(min(from_id,to_id), max(from_id,to_id))`. Because of that
index, a declined pair must delete the old row before a new request can be sent.

A test (`test/policy.test.ts`) walks every `.ts` file under `src/`, fails if any
`prepare(` appears outside `src/db/`, and fails if a registered query that
touches user data has neither an owner predicate nor a declared check. Another
test compares every table created by `migrations/*.sql` with the policy registry.

## Jam signaling

`POST /jam/rooms` creates a 6-character code from the unambiguous alphabet
`ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (no I, O, 0 or 1; 32^6 ≈ 1.07e9) with
`crypto.getRandomValues`, inserts the host as a member and stores a 2-hour
expiry. Codes are hashed by the same SQL parameters as everything else.

`GET /jam/rooms/:code/ws` verifies the Aurora session JWT, checks expiry and capacity, records
membership, then forwards the upgrade to the `JamRoom` Durable Object for that
code. The DO uses the WebSocket Hibernation API and relays only signaling:

```json
{ "type": "offer|answer|ice|join|leave|kick|connected", "from": "...", "to": "...", "data": {} }
```

* Maximum 16 KiB per message, 15 members per room, 2 hours per room.
* `from` is always replaced with the authenticated user id; a mismatching
  `from` closes the socket with 1008.
* `offer`, `answer` and `ice` are sent only to `to` when present; without `to`
  they are broadcast to the other members.
* Only the host may `kick`; the target receives close code 4003.
* `connected` means WebRTC succeeded. The client closes the signaling socket
  and the server drops the membership row.
* Idle sockets are closed after 10 minutes (close code 4001); an alarm also
  closes everything when the 2-hour room expires.
* The DO never sees audio, media keys or playback state. Host/queue state stays
  on the clients, as with the LAN Jam.

## Free-plan limits and how they fit

Cloudflare Workers Free (as of this backend):

| Resource | Free allowance |
| --- | --- |
| Workers requests | 100 000/day |
| Worker CPU | 10 ms per invocation |
| D1 reads | 5 000 000/day |
| D1 writes | 100 000/day |
| D1 storage | 5 GB |
| Durable Object requests | 100 000/day |

The code is designed for **fewer than 300 requests per active user per day**.
A normal client wakes up a handful of times per hour, not every minute:

* One snapshot download at start, one best-effort upload when the app pauses
  or closes, plus the «Sincronizar ahora» button. No polling and no timers.
* Presence at most every 2 minutes while the app is in the foreground (a
  4-hour session is about 120 writes); pause it when the app is hidden.
* Signaling only while a Jam is being established.

At that budget 100 000 Workers requests/day covers roughly 300+ active users.
Worst-case caps below are hard ceilings, not expected traffic.

| Limit | Value | Enforcement |
| --- | --- | --- |
| General requests | 60/min/user | `RATE_GENERAL` binding |
| Sync/message writes | 10/min/user | `RATE_WRITE` binding |
| Jam room creation burst | 5/min/user | `RATE_ROOMS` binding |
| Jam rooms | 5/hour and 20/day/user | D1 `jam_rooms` + `usage_daily` |
| Messages sent | 200/day/user | `usage_daily.messages` |
| Snapshot PUTs | 20/day/user | `usage_daily.writes` |
| Unauthenticated failures | 20/min/IP | `RATE_UNAUTH` binding |

`usage_daily` is one row per user per UTC day
(`requests, writes, messages` plus a `rooms` counter for the room ceiling). The
counter update runs in the same D1
batch as the write it accounts for and uses a conditional upsert, so checking a
cap costs no extra read. Over-limit writes return `429` with `Retry-After` and:

```json
{ "error": "limit", "limit": "messages" }
```

Daily counters reset at 00:00 UTC. Rate Limiting bindings are approximate and
per Cloudflare location; D1 daily counters are the strict backstop. The daily
cron deletes expired messages, presence, rooms, Jam invites and `usage_daily`
rows older than 7 days.

## Client rules

1. **Download** the snapshot once after sign-in restore. Send
   `If-None-Match: <last-version>`; a `304` means local data is already current.
2. **Merge** the remote items into the local `sync_meta` data with
   `(updatedAt, deviceId)` last-write-wins. Upload only when the merged result
   differs from the remote file, using `If-Match`; on `412`, repeat once
   (maximum three attempts).
3. **Upload** at most 10 and download at most 20 times per day per device,
   persisted in preferences; when a cap is reached the UI shows
   «Sincronización en pausa hasta mañana» and disables the button. Upload best
   effort on pause/close with a short timeout.
4. **Presence** at most every 2 minutes while the app is in the foreground.
5. **Jam**: keep the signaling WebSocket open only until WebRTC reports
   `connected`, then close it. Send `connected` first so the server also drops
   the membership row. Signaling messages are capped at 16 KiB; send SDP/ICE
   individually, not whole queues.
6. **Messages**: do not poll; fetch a conversation when opened and page with
   `before`.
7. **Errors**: `429` includes `Retry-After`; back off. `401` means the Aurora
   session must be refreshed once, then sign out. `409 profile_required` means
   `PUT /me` is needed.

## Security notes

* CORS is disabled: no `Access-Control-Allow-Origin`; `OPTIONS` returns 405.
* Every write requires `Content-Type: application/json`; malformed or oversized
  bodies are rejected before parsing.
* All SQL is parameterized in named statements. Room codes, refresh-token
  hashes and JWT signatures are the only capability-style checks.
* No tokens, cookies, user names, message bodies or IPs are logged.
* The body validation rejects unknown fields, control characters in IDs and
  non-HTTPS avatar/artwork URLs.
* Secrets live in Wrangler (`wrangler secret` or CI), never in this repository.

## Tests

`npm test` runs Vitest inside workerd with Miniflare-provided D1 and Durable
Object storage. Coverage includes:

* Sessions: valid, missing, expired, wrong issuer, `alg: none`, unsupported
  algorithm, bad signature, wrong header/claim type, future `nbf`.
* Discord sign-in: profile upsert, `global_name`, avatar URL, duplicate username
  suffix, Discord 401 → 401, refresh rotation and replay revocation, logout,
  ten-session cap, auth rate limit.
* Profiles, search, friend request lifecycle, messages and TTLs, presence,
  snapshot version conflicts (412), revalidation (304), restore, size cap,
  daily cap, cron cleanup.
* Isolation: another user cannot read, accept, delete, message or sync data
  belonging to the first user, including by passing their ids.
* Jam: room creation, WebSocket relay, host-only kick, spoofed `from`,
  oversized messages, `connected` teardown, capacity and expiry.
* Static policy scan described above, plus rate-limit and daily-cap responses.
