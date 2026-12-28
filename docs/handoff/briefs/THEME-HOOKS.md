# Task — per-theme hooks for shared pages (no visual change)

Why: four agents port the canvas design per theme, but these pages are a single shared widget, so a
theme cannot get its own layout without editing shared code (conflicts). `lib/features/home/
presentation/home_theme.dart` shows the pattern: the page keeps state/logic and builds a
`HomePageData` (data + callbacks) and a per-theme builder decides the layout.

Do the same for: Search (`lib/features/search/presentation/search_page.dart`), Library and playlist
detail (`lib/features/library/presentation/**`), DJ page (`lib/features/dj/presentation/dj_panel.dart`
and/or `dj_discovery_page.dart`), Jam page, Account/profile page, Settings page, Downloads page,
Equalizer, Artists page, Studio page, Spotify import page.
For each: a `<Feature>PageData` (immutable, everything the layout needs: state + callbacks) and a
`<Feature>Theme` dispatch by `AuroraThemeKind` → `presentation/themes/<theme>/<feature>_<theme>.dart`,
where EVERY theme initially returns the CURRENT layout (move the current body into a shared default
widget; themes call it). Result: pixel-identical app, but each theme now has its own file to edit.
Slush already has theme files for some features: keep them working.

Also (shared, needed by theme ports):
1. `MiniPlayerState` (lib/shared/widgets/mini_player_model.dart or where it lives): expose the next up
   to 3 queue tracks (title/artist/cover) read from existing queue state.
2. `MiniPlayerHost`: let the theme suppress the floating capsule when the theme draws its own player
   in the sidebar — a per-theme flag/callback, e.g. Brasa at width ≥ 900 with the rail expanded (Brasa's
   sidebar player lives in `lib/features/shell/presentation/` on another branch; just add the hook,
   default false for all themes).
3. Shell «Más»/overflow destinations: expose Studio (desktop only) and «Importar de Spotify» as
   navigable sections so theme menus can link them.

Rules: CLAUDE.md strict rules (≤ 800 lines, English code, no logic in widgets, no circular deps);
`test/architecture` green and do not add layer allowlist entries; `flutter analyze` clean; full
`flutter test` green (baseline 1852/0) — tests must not need changes except imports; add a test per
hook asserting each theme renders the default layout. Commit with
`Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. Report: per page the data class, files,
and anything that could not be hooked.
