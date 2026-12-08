# Task — second round of shared hooks for the theme ports (no visual change)

Read THEME-HOOKS.md (same folder) for the pattern already merged: `<Feature>PageData` +
`<feature>Themes` registry + per-theme files under `presentation/themes/<theme>/`, every theme
returning the default layout. Do, each with tests and its own commit:
1. Friends page (`lib/features/friends/presentation/friends_page.dart`): `FriendsPageData` +
   `friendsThemes`, default = current layout, so a theme can do its own 3-column page (status strip,
   friend list with search/filters/requests, chat, profile card). Keep the existing per-theme chat files.
2. `VideoDownloadsPage` and the home `DjPanel`: same hook pattern.
3. `HomePageData`: add `onLibrary`, `onDjPage`, `onProfile` callbacks wired by the shell (navigate to
   the library section, DJ page and account/profile).
4. Shell navigation history: `ShellScope` exposes `onBack`/`onForward` (+ `canGoBack`/`canGoForward`),
   backed by the shell's existing `_backStack` plus a new forward stack (cleared on new navigation);
   unit/widget test. Do not change any theme's top bar (themes wire it themselves).
5. Move `PlaylistCover`/`PlaylistPhoto` (library presentation) to `lib/shared/widgets/` so every theme
   can use them without a layer exception; update imports; remove now-stale allowlist entries.
6. Wire `MiniPlayerHost.suppressFor` from a per-theme registry (each theme file can return a predicate;
   all return null for now) in `aurora_shell.dart`/`buildShellMiniPlayer`.
Rules: CLAUDE.md strict rules; no new allowlist entries; `flutter analyze` clean; full `flutter test`
green, count ≥ 1866; commit message ends with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
Report: per item, files and anything not done.
