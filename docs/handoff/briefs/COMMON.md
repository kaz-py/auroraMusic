# Common rules for every Aurora worker (read fully before starting)

Repository: Aurora Music, Flutter (Dart) + Rust, package name `aurora_music`.
You work ONLY inside your own git worktree. Never push, never touch other branches.

## Hard rules (a diff that breaks any of these is rejected)

1. **Max 800 lines per source file** (Dart, Rust, Kotlin, C++, TS, scripts, tests).
   Generated code is exempt: `lib/bridge/`, `frb_generated*`, `*.g.dart`, plugin registrants.
   Do not "cheat" the limit: no line compaction, no `part`/`part of` files, no `_2.dart` splits,
   no deleting useful comments. Split by real responsibility.
2. **All code in English**: identifiers, file names, comments, doc comments, test names, log
   and internal error messages. User-visible UI strings stay as they are (Spanish) unless the
   brief says otherwise. When you move or touch Spanish comments/identifiers, translate them.
3. **Modular**: one responsibility per file; widgets contain no business logic, network, disk
   or platform calls; dependencies passed through constructors; no new global singletons;
   no circular imports; use other modules only through their public API; named constants
   instead of repeated magic numbers/strings; no speculative abstractions.
4. **Behavior must not change** unless your brief explicitly asks for a behavior change.
   Refactors are pure moves/extractions.
5. **Public names that must keep working** (tests import them): `AppController`,
   `controllerProvider`, `Track`, `AudioBackend`, `SourceBackend`, `StreamOrchestrator`,
   `AudioProxy`, `JamChannel`, `SpotifyCatalog`, `LyricsService`, `SuggestionsApi`,
   `AuroraApp`, and anything else a test under `test/` references. If you move a public
   symbol, update every import in `lib/` and `test/`.
6. **Forbidden** (project policy): YouTube PO/BotGuard tokens, signature/`n` deciphering,
   bypassing site restrictions (e.g. Premium features), letting a YouTube/googlevideo URL reach
   the Rust decoder or Media3 without the local `AudioProxy`. Never impersonate another
   service's official client (e.g. Spotify's client ID). Never commit or print secrets,
   tokens, cookies, keystores, `key.properties`.
7. Do not touch: `diseñoidea/`, `.agents/`, `skills-lock.json`, `DESIGN.md`, `lib/bridge/`
   (generated), `.github/`, unless your brief says so.
8. Do not add packages unless your brief says so.
9. No destructive git (reset --hard, clean, stash drop, force).

## Tooling (Linux)

```
export PATH="$HOME/.cargo/bin:$HOME/development/flutter/bin:$HOME/development/jdk-21/bin:$HOME/.local/bin:$PATH"
export JAVA_HOME=$HOME/development/jdk-21 ANDROID_HOME=$HOME/Android/Sdk
flutter pub get
cargo build --release --manifest-path rust/Cargo.toml   # needed once before flutter test
flutter analyze                  # must report "No issues found!"
flutter test <paths>             # see your brief for which tests
dart format <changed files>
wc -l <files>                    # check the 800-line limit
```

Known baseline: on Linux, 16 tests already fail before any change (artist_mode_test,
follow_widgets_test, source_backend_test, safe_area_themes_test, one ui_guard case). Your
change must not add failures. If you are unsure whether a failure is yours, run the same
test on the base commit (`git stash` is forbidden; use `git worktree add` of the base commit
in /tmp instead, or compare against the list above).

## Finish

- Commit in your worktree with a short imperative English message, ending with a blank line
  and `Co-Authored-By: Claude <noreply@anthropic.com>`. The co-author line is fixed
  by project rules.
- Then print a final report: files created/changed with line counts, what moved where,
  commands you ran with their results (analyze, tests), and anything you could not finish.
  Be honest: if something fails, say so.
