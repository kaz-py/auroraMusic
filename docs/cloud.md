# Cloud backend (`cloud/`)

Cloudflare Workers + D1 + one Durable Object. This folder will replace the
Supabase backend; it stores no passwords, only Clerk-issued identities. The
Flutter client is a separate task, so this document describes the HTTP/WS
contract it must implement.

## Layout

```
cloud/
  migrations/0001_init.sql   D1 schema, CHECK constraints and FKs
  src/index.ts               Worker entry: routes + scheduled handler
  src/router.ts              path matching, auth gate, per-user rate limit
  src/auth/                  Clerk JWT (RS256) and JWKS cache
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
3. Replace the Clerk placeholders in `[vars]`: `CLERK_ISSUER` and
   `CLERK_JWKS_URL`. Set `CLERK_AUDIENCE` only if your Clerk JWT uses a custom
   audience; leaving it empty skips `aud`/`azp` checks.
4. Apply the schema: `npm run db:migrate:remote`.
5. `npm run deploy`.

`wrangler.toml` contains placeholders only: no account ids, real database ids,
cookies or secrets. Never commit those.

## Authentication

* `GET /health` is the only public route.
* Every other HTTP route requires `Authorization: Bearer <Clerk session JWT>`.
* The Jam WebSocket accepts the same token in `?token=` or as one of the
  `Sec-WebSocket-Protocol` values (a comma-separated list; the JWT is the value
  with two dots). Prefer the header in production because URLs can end up in
  access logs.
* Verification is RS256 with WebCrypto against the Clerk JWKS. The worker
  checks `iss`, `exp`, `nbf` (60 s skew) and optional `aud`/`azp`. Any other
  `alg`, including `none`, is rejected.
* JWKS keys are cached in module memory for 10 minutes. An unknown `kid`
  triggers a refetch, but at most once per minute. `sub` is the user id used
  everywhere in the database.

The client should call `PUT /me` once after login to create its profile
(username and optional avatar). Routes that create rows owned by the user
return `409 profile_required` until that call succeeds.

## API

All request and response bodies are JSON. Unknown body fields are rejected.
Bodies are capped at 64 KiB, except `POST /sync` (512 KiB) so a batch may carry
large playlists. `POST`/`PUT` require `Content-Type: application/json`.

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/health` | liveness, no auth |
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
| GET | `/sync?since=&limit=` | items with `seq > since`, limit ≤500 |
| POST | `/sync` | `{items:[≤200]}` |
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

Each item is:

```json
{
  "kind": "favorites|playlists|history|taste|vetoes|settings",
  "item_id": "1..64 safe characters",
  "payload": {},
  "updated_at": 1730000000000,
  "device_id": "device-a",
  "deleted": false
}
```

* Last-write-wins by `(updated_at, device_id)`; on equal timestamps the larger
  `device_id` wins. The server never invents `updated_at`.
* Every accepted write stores the user's next `seq` on the row. `GET /sync`
  returns rows ordered by `seq` plus `{items, next, seq}`:
  `next` is the last returned seq (pass it as `since`), `seq` is the current
  server cursor. Sequence numbers can have gaps; they are a cursor, not a
  count.
* Payload caps: favorites 4 KiB, playlists 512 KiB, everything else 16 KiB.
* Server trims per user: favorites 10 000, playlists 300, history 500 newest.
* Tombstones (`deleted: true`) are kept for 90 days so a deletion propagates,
  then removed by cron.

## Emulated row-level security

Route handlers never receive a raw `D1Database`. After authentication the
router builds `ScopedDb(userId)` (`src/db/scoped_db.ts`), which exposes only
named methods. Every statement is bound to `user_id`/`from_id`/`host_id`, or
explicitly gated by a named check:

* `areFriends(a, b)` — an accepted `friend_requests` row links both users.
* `jamCode(code)` — the random room code is the capability.
* `roomMember(code, userId)` — the user joined that room.

`src/db/policies.ts` mirrors the old Supabase policies table by table. There is
no `friendships` table: an accepted request **is** the friendship, so accepting
and unfriending are one-row operations. `friend_requests` has a unique index on
the unordered pair `(min(from_id,to_id), max(from_id,to_id))`. Because of that
index, a declined pair must delete the old row before a new request can be sent.

A test (`test/policy.test.ts`) walks every `.ts` file under `src/`, fails if any
`prepare(` appears outside `src/db/`, and fails if a registered query that
touches user data has neither an owner predicate nor a declared check. Another
test compares the tables in `migrations/0001_init.sql` with the policy registry.

## Jam signaling

`POST /jam/rooms` creates a 6-character code from the unambiguous alphabet
`ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (no I, O, 0 or 1; 32^6 ≈ 1.07e9) with
`crypto.getRandomValues`, inserts the host as a member and stores a 2-hour
expiry. Codes are hashed by the same SQL parameters as everything else.

`GET /jam/rooms/:code/ws` verifies the JWT, checks expiry and capacity, records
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

* Sync pull at start and every 30 minutes only while in the foreground,
  roughly 20/day during a long session.
* Presence at most every 2 minutes while the app is in the foreground (a
  4-hour session is about 120 writes); pause it when the app is hidden.
* Sync push debounced 5 minutes, so a listening session produces a few
  batches, not one per track.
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
| Sync POSTs | 300/day/user | `usage_daily.writes` |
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
cron deletes expired messages, presence, rooms and Jam invites, tombstones
older than 90 days, and `usage_daily` rows older than 7 days.

## Client rules

1. **Push** after a 5-minute debounce, at most 200 items per POST. Do not push
   on every favorite or playback.
2. **Pull** on app start and every 30 minutes in the foreground. Never pull in
   the background. Resume with `since=<next>` and stop when `items` is empty.
3. **Presence** at most every 2 minutes while the app is in the foreground.
4. **Jam**: keep the signaling WebSocket open only until WebRTC reports
   `connected`, then close it. Send `connected` first so the server also drops
   the membership row. Signaling messages are capped at 16 KiB; send SDP/ICE
   individually, not whole queues.
5. **Messages**: do not poll; fetch a conversation when opened and page with
   `before`.
6. **Errors**: `429` includes `Retry-After`; back off. `401` means the Clerk
   session must be refreshed. `409 profile_required` means `PUT /me` is needed.

## Security notes

* CORS is disabled: no `Access-Control-Allow-Origin`; `OPTIONS` returns 405.
* Every write requires `Content-Type: application/json`; malformed or oversized
  bodies are rejected before parsing.
* All SQL is parameterized in named statements. Room codes and JWT signature
  checks are the only capability-style checks.
* No tokens, cookies, user names, message bodies or IPs are logged.
* The body validation rejects unknown fields, control characters in IDs and
  non-HTTPS avatar/artwork URLs.
* Secrets live in Wrangler (`wrangler secret` or CI), never in this repository.

## Tests

`npm test` runs Vitest inside workerd with Miniflare-provided D1 and Durable
Object storage. Coverage includes:

* JWT: valid, expired, wrong issuer, `alg: none`, bad signature, unknown kid,
  JWKS refetch throttle.
* Profiles, search, friend request lifecycle, messages and TTLs, presence,
  sync conflicts/trims/caps, cron cleanup.
* Isolation: another user cannot read, accept, delete, message or sync data
  belonging to the first user, including by passing their ids.
* Jam: room creation, WebSocket relay, host-only kick, spoofed `from`,
  oversized messages, `connected` teardown, capacity and expiry.
* Static policy scan described above, plus rate-limit and daily-cap responses.
