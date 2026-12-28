# Task P2-DART — switch Aurora's DJ to ranker v2 + negative feedback + cold start

Owned: `lib/features/dj/**`, `lib/app/queue_engine.dart`, `lib/app/dj_coordinator.dart`,
`lib/shared/widgets/track_actions.dart` (only to add actions), new files you create, tests for them.
Rust already provides (generated Dart in `lib/bridge/api/dj.dart`): `djBuildTokenStatsV2`,
`djEmbedTrackV2`, `djBuildTasteProfileV2`, `djRankCandidatesV2` and `*V2` structs (read
`rust/src/api/dj.rs` and `rust/crates/aurora_ai_dj/src/{embed_v2,profile_v2,rank_v2}` for semantics).

Do:
1. One ranker: autoplay (`SuggestionsApi`), Jam suggestions, personal DJ and the home «Recomendado» /
   «Descubrir» rows all rank through `djRankCandidatesV2`. `SuggestionsApi` keeps gathering candidates
   (buckets, ladder, sources) but no longer ranks in Dart; remove the Dart MMR/score code paths that
   become dead (keep public names tests use; update tests to the new behavior where they asserted the
   old weights, explaining each change in the report).
2. When v2 returns `needs_more`, fetch more candidates (YouTube radio/related, Last.fm, profile searches,
   then library) and re-rank — never fill with unrelated tracks; the queue must still never end.
3. Negative feedback, persisted in the local database/settings (same storage as other DJ data) and
   exposed for sync later as kind `vetoes`:
   - «No me gusta» on a track (track menu via `track_actions.dart`, and in the player where the like
     button is; one entry point per place is enough) → dislike track, skip it if playing.
   - «No recomendar este artista» → veto artist; a list of vetoed artists/tracks with «Deshacer» in the
     DJ settings panel (`dj_panel.dart` / `dj_filters_panel.dart`).
   - Skips: record skip with fraction heard (mid-track skips too); skipped plays do not count as positive
     history.
4. Cold start: if there are no likes/history, the DJ panel shows «Elige 3 a 5 artistas que te gusten»
   (search + chips) and seeds the profile; no alphabetical fallback.
5. Pass Last.fm / artist-graph tags into v2 embeddings when available; build `TokenStats` from the
   library once and cache/invalidate it when the library changes.
6. `tool/dj_eval.dart`: reads the user's local library/history (path argument to the app's data dir, read
   only) and prints v1 vs v2 hit-rate@20 / vetoed share / diversity via the Rust eval (or by calling the
   bridge). Do not run it on real user data yourself; just make it work against a fixture.
Tests: ranking goes through v2; needs_more triggers refill without filler; dislike/veto excluded forever;
undo works; cold start UI (narrow + text scale); skip fraction recorded.
