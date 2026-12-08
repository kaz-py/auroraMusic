# Task P3-CLOUD — Cloudflare Workers + D1 backend for Aurora (`cloud/`)

Read `COMMON.md` first. You own ONLY the new folder `cloud/` (and a short `docs/cloud.md`).
Do not touch any Dart/Rust code. This replaces Supabase later; the Flutter client is a separate task.

## Stack
- TypeScript, Wrangler (devDependency, use `npx wrangler`), Workers runtime, D1, one Durable
  Object class, Rate Limiting binding, Cron Trigger. Tests: `vitest` +
  `@cloudflare/vitest-pool-workers` with local D1/DO (Miniflare). Node 26 / npm 11 available.
- Pin exact dependency versions in `package.json`; commit `package-lock.json`.
- Every file ≤ 800 lines (aim ≤ 300), English, modular: `src/index.ts` (router only),
  `src/auth/`, `src/db/`, `src/routes/<area>.ts`, `src/jam/room.ts` (Durable Object),
  `src/limits.ts`, `src/validation.ts`, `src/cron.ts`.
- `wrangler.toml` with placeholders only (no real IDs/secrets): D1 binding `DB`, DO binding
  `JAM_ROOM`, rate limit bindings, cron `0 4 * * *`, vars `CLERK_ISSUER`, `CLERK_JWKS_URL`,
  `CLERK_AUDIENCE` (optional). Free plan compatible (SQLite-backed Durable Objects, `new_sqlite_classes`).

## Auth: Clerk JWT (no passwords stored anywhere)
- Every route except `GET /health` requires `Authorization: Bearer <Clerk session JWT>`.
- Verify RS256 with WebCrypto against the JWKS (cache keys in module memory with a TTL, refetch on
  unknown `kid`, at most once per minute). Check `iss` == CLERK_ISSUER, `exp`, `nbf` (60 s skew),
  `aud`/`azp` when configured. Reject `alg` other than RS256. `sub` is the user id.
- Tests must use a locally generated RSA key + a fake JWKS (inject the JWKS fetcher), covering:
  valid, expired, wrong issuer, wrong alg/none, bad signature, unknown kid.

## Emulated RLS (mandatory)
- Route handlers never get the raw `D1Database`. After auth they receive `ScopedDb(userId)` from
  `src/db/scoped_db.ts`, which exposes only named, prepared queries; every query is bound to the
  caller's `user_id` or goes through a check function (`areFriends(a,b)`, `isRoomMember`).
- `src/db/policies.ts`: a registry `table -> { read, insert, update, delete }` rule descriptions,
  mirroring the old Supabase policies (summarized below).
- A test scans every `.ts` file under `src/` for SQL strings (`prepare(` calls) and fails if any
  SQL appears outside `src/db/`, or if a query touching a user table lacks a `user_id`/owner
  predicate and is not listed as using a check function.
- Isolation tests: user A cannot read, modify or delete B's data via any route, including by
  passing B's ids in the body/query.

## Schema (`cloud/migrations/0001_init.sql`, with CHECK constraints and FKs)
- `profiles(user_id TEXT PK, username TEXT UNIQUE CHECK(username GLOB '[a-z0-9_.]*' AND length BETWEEN 3 AND 24), avatar_url TEXT CHECK(length<=512), updated_at INTEGER)`
  — upserted from the JWT on `PUT /me` (username chosen by user; validate).
- `friend_requests(id, from_id, to_id, status CHECK IN('pending','accepted','declined'), created_at, CHECK(from_id<>to_id))`
  + unique unordered pair index. Only the recipient may accept/decline; either side may delete.
- `friendships` may be derived from accepted requests (your choice; document it).
- `friend_messages(id, from_id, to_id, kind CHECK IN('text','track','playlist','jam'), body TEXT CHECK(length(body)<=65536), created_at, expires_at)`
  — only between accepted friends; TTL 30 days; jam invites expire after 2 h.
- `sync_items(user_id, kind CHECK IN('favorites','playlists','history','taste','vetoes','settings'), item_id, payload TEXT, updated_at INTEGER, device_id TEXT, deleted INTEGER, seq INTEGER, PRIMARY KEY(user_id, kind, item_id))`
  + `sync_seq(user_id PK, seq INTEGER)`. Payload caps: favorites 4 KB, playlists 512 KB, taste 16 KB, others 16 KB.
- `jam_rooms(code TEXT PK, host_id, created_at, expires_at, max_members CHECK(<=15))` and
  `jam_members(code, user_id)` if needed by invites; the live state lives in the Durable Object.

## Routes (JSON in/out, strict validation of every field, 64 KB body cap except playlists 512 KB)
- `GET /health`
- `GET /me`, `PUT /me` (username, avatar_url)
- `GET /users/search?q=` (prefix on username, min 3 chars, max 20 results, only public fields)
- Friends: `GET /friends`, `POST /friends/requests {username}`, `POST /friends/requests/:id/accept|decline`,
  `DELETE /friends/requests/:id`, `DELETE /friends/:userId`
- Messages: `GET /messages/:friendId?before=&limit=` (≤50), `POST /messages/:friendId {kind, body}`
- Presence (cheap): `PUT /presence {status, track?}` stored in a small table with TTL 5 min;
  `GET /friends` includes presence. Clients call it at most every 2 min in foreground.
- Sync: `GET /sync?since=<seq>&limit=<≤500>` → `{items, next, seq}`; `POST /sync {items[≤200]}`:
  each item `{kind,item_id,payload,updated_at,device_id,deleted}`; LWW by (updated_at, device_id);
  every accepted write bumps the user's seq and stores it on the row. Server trims: favorites ≤10 000,
  playlists ≤300, history ≤500 newest (delete oldest), per user.
- Jam: `POST /jam/rooms` → `{code}` (6 chars, unambiguous alphabet, crypto random);
  `GET /jam/rooms/:code/ws` → WebSocket upgrade to the room's Durable Object.
  The DO (`JamRoom`, WebSocket Hibernation API) only relays WebRTC signaling between host and guests:
  messages `{type:'offer'|'answer'|'ice'|'join'|'leave'|'kick', to?, from, data}` with size ≤16 KB,
  ≤15 members, host-only `kick`, room expires after 2 h, idle sockets closed after 10 min, and a
  member is dropped once it reports `connected` (clients close the socket after WebRTC connects).
  Authenticate the WS with the JWT (query param `token` or `Sec-WebSocket-Protocol`), verified
  before upgrade.

## Strict free-plan limits (`src/limits.ts`, all constants named and documented)
- Rate Limiting binding per user (and per IP for unauthenticated failures): e.g. 60 req/min general,
  10 req/min for writes to sync/messages, 5 rooms/hour.
- Daily caps per user: 200 messages, 300 sync POSTs, 20 rooms. Track daily counters with ONE row per
  user per day (`usage_daily(user_id, day, requests, writes, messages)`) updated in the same batch as
  the write it accounts for (no extra round trip for reads).
- Reject with 429 + `Retry-After` and a JSON `{error:'limit', limit:'...'}`.
- Cron (`src/cron.ts`): delete expired messages/invites/presence/rooms, tombstones older than 90 days,
  `usage_daily` older than 7 days.
- `docs/cloud.md`: explain the free limits (Workers 100k req/day, 10 ms CPU; D1 5M reads/day, 100k
  writes/day, 5 GB; DO 100k req/day), the per-user budget (< 300 requests/day per active user) and the
  client rules (push debounce 5 min, batch ≤200, pull on start + every 30 min in foreground, never in
  background; presence ≤ every 2 min; signaling socket closed once P2P is up).

## Security
- Constant-time compares where relevant, no secrets in code or logs, no PII in logs, CORS off
  (native clients only), `Content-Type` check, JSON parse errors → 400, unknown fields rejected,
  all SQL parameterized.

## Acceptance (in `cloud/`)
```
npm ci && npm test        # all green
npx tsc --noEmit          # no type errors
npx wrangler deploy --dry-run --outdir /tmp/claude-1000/s/374631924378/scratchpad/cloud-dry   # bundles
wc -l src/**/*.ts test/**/*.ts
```
