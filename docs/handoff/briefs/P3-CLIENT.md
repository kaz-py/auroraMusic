# Task P3-CLIENT — Aurora client for the Cloudflare backend (replaces Supabase)

Read `docs/cloud.md` and `cloud/src/**` first (the Worker is done: routes, sync, friends, messages,
presence, Jam signaling Durable Object). Owned: `lib/features/account/**`, `lib/features/friends/**`,
`lib/features/online/**`, `lib/features/jam/data/**` and `lib/features/jam/**/transport*` (NOT
`jam_suggestions.dart`, NOT presentation of other features), `lib/core/feature_flags.dart`,
`lib/core/online_status.dart`, `lib/features/settings/presentation/settings_account_sections.dart`,
`cloud/**` (small fixes only, keep its 68 tests green: `cd cloud && npm test`), `pubspec.yaml`
(add `flutter_webrtc`, remove `supabase`), docs `docs/servicios_en_linea.md`, `docs/jam.md`.

## Auth: Clerk as OAuth 2.0 provider, Authorization Code + PKCE (S256), public client
Clerk's Flutter SDK does not support Windows/Linux, so implement the flow yourself:
- Config via `--dart-define`: `AURORA_CLOUD_URL`, `AURORA_CLERK_FRONTEND_API` (e.g.
  https://xxx.clerk.accounts.dev), `AURORA_CLERK_OAUTH_CLIENT_ID`. Missing any → cloud features off with
  a clear Spanish message, never a crash.
- Endpoints: `<frontend>/oauth/authorize`, `/oauth/token`, `/oauth/userinfo`, `/oauth/token/revoke`.
  Scopes `openid profile email offline_access`. Access tokens are JWTs (`typ: at+jwt`, ~1 day), refresh
  tokens rotate on every use (store the new one each time).
- Desktop: loopback `HttpServer` on 127.0.0.1, port random, path `/callback`, opened with
  `url_launcher`; validate `state`; close the server after one request or 5 min. Because Clerk may
  require exact redirect URI match, also support a FIXED port from `--dart-define=AURORA_CLERK_LOOPBACK_PORT`
  (default 53682) and use it when set. Android: custom scheme `aurora://auth-callback` (intent filter in
  AndroidManifest; you may edit `android/app/src/main/AndroidManifest.xml` only for that).
- Tokens only in `flutter_secure_storage`; never logged; sign-out revokes the refresh token.
- `AuthService` interface (domain) + `ClerkAuthService` (data); username/avatar come from userinfo and
  are upserted to the Worker profile on first sign-in.
- Worker side: verify that `cloud/src/auth` accepts Clerk OAuth access tokens: `typ` `at+jwt`, `aud`
  absent unless configured, `azp`/`client_id` = configured client id when set, `sub` = user id. Fix and
  add tests if not.

## Sync, friends, chat, presence
- `CloudSyncRemote implements SyncRemote` (existing interface; `sync_store.dart` reused): pull
  `since=seq` pages, push batches ≤ 200 with 5-min debounce, pull on open + every 30 min in foreground,
  never in background, kinds incl. `vetoes` (DJ dislikes/vetoes, written by another worker into local
  storage — just sync the kind generically).
- Client daily request budget (default 250/day/device, persisted): when exceeded, stop and show
  «Sincronización en pausa hasta mañana».
- Friends + friend chat on the Worker routes; presence slow poll only while app is in foreground.
- Replace all Supabase code paths; rename `kSupabaseEnabled` → `kCloudEnabled` (+ `cloudServicesEnabled`);
  delete `supabase_jam_transport.dart`, `docs/*_supabase.sql`.

## Jam over WebRTC
- `WebRtcJamChannel implements JamChannel` with `flutter_webrtc`, ICE `stun:stun.l.google.com:19302`
  only, star topology around the host, two DataChannels: `jam` (reliable, ordered, existing protocol
  messages, same validation as today) and `chat` (reliable; chat kept in memory only). Signaling over the
  Durable Object WebSocket (token in subprotocol/query as the Worker expects), closed once connected.
- If ICE fails: show the real error («Sin conexión directa (ICE): …») and offer LAN Jam with QR (kept).
- Keep the LAN transport working unchanged.
Tests: PKCE (verifier/challenge, state mismatch rejected), token refresh rotation + secure storage fake,
loopback server single-use, CloudSyncRemote against a fake HTTP client (paging, batching, budget),
WebRtcJamChannel with a fake peer factory (message routing, chat channel, ICE failure → error), no
Supabase import remains (`grep`), settings UI narrow + text scale.
