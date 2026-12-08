# Amendment to P3-CLIENT — sign-in is now DISCORD ONLY (Clerk is dropped)

This overrides every Clerk part of P3-CLIENT.md. Everything else in P3-CLIENT (Supabase removal,
CloudSyncRemote, budget, friends, friend chat in Aurora via the Worker, presence, WebRtcJamChannel with
P2P chat) stays exactly as specified. Your worktree already contains your previous, unfinished work on
this task (Supabase removal etc.): inspect `git status`/`git diff` first and continue from it; drop any
Clerk code you had started. No Clerk anywhere (code, config, docs, tests).

## Flow
1. App (desktop & Android): Discord OAuth2 Authorization Code + PKCE (S256) as a PUBLIC client, no
   client secret. Authorize URL `https://discord.com/oauth2/authorize` with `response_type=code`,
   `client_id`, `scope=identify`, `redirect_uri`, `state`, `code_challenge`, `code_challenge_method=S256`,
   `prompt=none` omitted. Token exchange `POST https://discord.com/api/oauth2/token`
   (`application/x-www-form-urlencoded` only): `grant_type=authorization_code`, `code`, `redirect_uri`,
   `client_id`, `code_verifier`.
   - Desktop redirect: loopback `http://127.0.0.1:<port>/callback`, port from
     `--dart-define=AURORA_DISCORD_LOOPBACK_PORT` (default 53682) because Discord matches the registered
     URI; single-use server, `state` check, 5-min timeout, browser page «Listo, ya puedes volver a Aurora».
   - Android: `aurora://auth-callback` (intent filter; you already touched the manifest).
   - Client id: `--dart-define=AURORA_DISCORD_CLIENT_ID` (already used by Rich Presence; same app).
2. App → Worker `POST /v1/auth/discord` with the Discord access token (body, HTTPS). The Worker calls
   `GET https://discord.com/api/users/@me` once, rejects on non-200, then upserts the profile
   (user_id = `discord:<id>`, username = `global_name ?? username`, avatar URL
   `https://cdn.discordapp.com/avatars/<id>/<hash>.png?size=128` or null) and returns its OWN session:
   - access token: JWT HS256 signed with secret `SESSION_SIGNING_KEY` (wrangler secret; min 32 bytes;
     tests use a fake), claims `iss` = worker origin constant, `sub`, `iat`, `exp` (+1 h), `typ`
     `aurora-access`; verification enforces alg HS256 only, `typ`, `iss`, `exp`/`nbf` with 60 s skew,
     constant-time signature compare.
   - refresh token: 32 random bytes base64url, stored only as SHA-256 hash in a new D1 table
     `sessions` (id, user_id, token_hash, device_label, created_at, expires_at +90 d, rotated_from), rotated
     on every `POST /v1/auth/refresh` (reuse of an already-rotated token revokes the whole chain);
     `POST /v1/auth/logout` revokes. Max 10 sessions/user (oldest evicted). Cron cleanup removes expired.
   - The Discord access token is discarded by both sides after this call (not stored).
   - Rate limits: auth routes use `RATE_UNAUTH` per IP; daily cap counted in `usage_daily`.
3. Replace Clerk JWT/JWKS verification in `cloud/src/auth/**` with the session verification above;
   remove `CLERK_*` vars from `wrangler.toml`, add `DISCORD_API_BASE` var (default
   `https://discord.com/api`, overridable in tests) and document `SESSION_SIGNING_KEY` as a secret.
   New migration `cloud/migrations/0002_sessions.sql` (do not edit 0001: it is already applied in prod).
   `ScopedDb` / policies: register `sessions` (owner-only). Keep all existing tests green, replacing the
   Clerk-specific JWT tests with equivalent ones for the new tokens (alg none, wrong alg, bad sig,
   expired, wrong typ/iss, refresh rotation & reuse detection, logout, Discord 401 → 401, profile upsert).
4. App: `AuthService` (domain) + `DiscordAuthService` (data): sign in, refresh (on 401 once, then
   sign-out), sign out; tokens only in `flutter_secure_storage`, never logged. UI in account settings:
   «Iniciar sesión con Discord» button (Discord blurple is allowed only on that button's icon; the button
   follows the theme), signed-in state with Discord avatar + name, «Cerrar sesión». No email/password
   fields anywhere.
5. Docs: `docs/cloud.md` and `docs/servicios_en_linea.md` describe the Discord flow and the setup:
   Discord Developer Portal → app → OAuth2 → add redirects `http://127.0.0.1:53682/callback` and
   `aurora://auth-callback`, enable «Public Client»; `npx wrangler secret put SESSION_SIGNING_KEY`.
Acceptance additionally: `cd cloud && npm test && npx tsc --noEmit` green.
