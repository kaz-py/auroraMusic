# Task P3-SNAPSHOT — replace per-item sync with a per-user snapshot file (user decision)

Why: per-item rows cost one D1 row write per favorite (importing 5 000 Spotify likes = 5 000 writes; the
free plan allows 100 000/day in total). The user wants one file per user, replaced on each sync.

Owned: `cloud/**` (sync parts), `lib/features/account/**` (sync parts), docs `docs/cloud.md`,
`docs/servicios_en_linea.md`, and the tests for them. Keep everything else (Discord auth, friends,
messages, presence, Jam) untouched and green.

## Server (Worker + D1)
- New migration `cloud/migrations/0003_sync_snapshots.sql` (never edit applied migrations 0001/0002):
  table `sync_snapshots(user_id PK, version INTEGER NOT NULL, data BLOB NOT NULL, size INTEGER,
  updated_at, device_id, prev_version, prev_data BLOB, prev_updated_at)` with CHECK size ≤ 1 MiB.
  Drop `sync_items` and `sync_seq` in the same migration (no production data exists yet). Register the
  table in the policy registry (owner-only), remove old sync queries/routes/tests.
- `GET /v1/sync/snapshot` → 200 `{version, updatedAt, deviceId}` + body, or 204 if none. Use ETag =
  version and support `If-None-Match` → 304 (no body read cost beyond one row).
- `PUT /v1/sync/snapshot` with header `If-Match: <version>` (or `0` for first upload) and the gzip body
  (Content-Type application/gzip, ≤ 1 MiB): atomic `UPDATE … WHERE user_id=? AND version=?` that moves
  current data into `prev_*` and stores the new one with version+1; on mismatch → 412 with the current
  version (client must re-download, merge, retry). 1 row write per sync.
- `POST /v1/sync/snapshot/restore-previous` swaps current and previous (for a corrupted upload).
- Limits: `usage_daily.writes` cap 20 PUTs/day/user, `RATE_WRITE` binding; body size enforced before
  reading the whole stream.

## Client
- Snapshot format: gzip of JSON `{format: 1, items: {"<kind>:<id>": {kind, id, payload, updatedAt,
  deviceId, deleted}}}` with the same kinds as before (favorites, playlists, history (newest 500),
  taste, vetoes, settings). Tombstones kept 90 days then dropped on merge.
- `SnapshotSyncService` (application) + `CloudSnapshotRemote` (data), reusing the existing local
  `sync_store.dart` change tracking and LWW rules (updatedAt, then deviceId) — merge is pure Dart, unit
  tested: download (If-None-Match) → merge remote into local → if local changed relative to remote,
  upload with If-Match → on 412 repeat once (max 3 attempts) → apply merged result locally.
- When: on app start (after sign-in restore), on app close/pause (best effort, short timeout), and a
  «Sincronizar ahora» button in account settings showing «Última sincronización: hace N min» and errors
  in Spanish. No timers, no background sync. Client cap: 10 uploads + 20 downloads per day per device,
  persisted; when exceeded: «Sincronización en pausa hasta mañana» (button disabled with that text).
- Remove the per-item push/pull code paths, 5-min debounce and 30-min polling.
Tests: server version/412/304/restore/size cap/daily cap/isolation (user A cannot read or write B's
snapshot); client merge (concurrent edits on two devices both survive, deletion propagates, tombstone
expiry, history trim), 412 retry loop, caps, close-time sync timeout, UI narrow + text scale.
Acceptance: `cd cloud && npm test && npx tsc --noEmit`, `flutter analyze`, full `flutter test` green.

## Also in this task
1. SECURITY FIX (auth): `POST /v1/auth/discord` currently trusts any Discord token with `identify`, so a
   token minted for ANOTHER Discord application would log in as that user (token substitution). Call
   `GET {DISCORD_API_BASE}/oauth2/@me` instead of `/users/@me`; require 200, `application.id ===
   env.DISCORD_CLIENT_ID` (new `[vars]` entry; placeholder in wrangler.toml, fail closed if unset),
   `scopes` includes `identify`, `expires` in the future; take the user from its `user` field. Tests:
   foreign application id → 401, missing var → 500/closed, happy path.
2. Wire the DJ feedback into the snapshot: `DjFeedback.syncKind` / `djVetoRows` (in
   `lib/features/dj/application/dj_feedback.dart`, read-only for you except adding an apply-from-sync
   hook if needed) become kind `vetoes` items; merged remote vetoes/dislikes are applied locally.
3. Docs: remove remaining Supabase mentions in `README.md`, `docs/LINUX.md`, `CLAUDE.md` (only the
   Supabase/Clerk lines: replace with the Cloudflare + Discord setup in one short paragraph each).
   Do not touch `.github/`.
