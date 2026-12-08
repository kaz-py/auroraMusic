# Addendum — port ONLY the screens named in your prompt (small, complete batch)

Same rules as PORT-DESIGN.md (read it). Previous agents already ported this theme's shell; do not redo it.
For EACH screen named in your prompt:
1. Read its canvas board(s) (desktop main file; and the `Movil*` file only if named) from the canvas
   (read_file with `paths` → saved on disk). Read the current Flutter page for that screen in this theme.
2. Rebuild the page structure to match the board: same sections in the same order, same grid/columns,
   card types, headings and copy (Spanish), spacing, typography, radii, borders and colors. Use the
   theme's existing tokens/widgets; create new theme widgets in the theme's own folder when needed.
   Wire them to the SAME controllers/providers the current page uses (no new business logic; if the
   design shows data the app does not have, omit that element and list it in the report).
3. Keep files ≤ 800 lines (split by widget).
After the batch: `dart format`, `flutter analyze` clean, full `flutter test` green (fix or update only
tests that assert the old layout of these screens, saying why), then ONE commit with
`Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. Report (≤ 200 words): per screen
matched / partial (what is missing and why), test numbers.

## Clarifications (from the orchestrator, apply to every batch)
- The page must look like the board: REMOVE sections the board does not show (old shelves, extra
  recommendation rows, mood chips…). Keep their logic available elsewhere only if another board shows it.
- Do NOT add entries to `test/architecture/layer_allowlist.dart`. If you need a widget from another
  feature's presentation (e.g. `PlaylistCover`), list it in the report as a shared change instead and use
  a theme-local equivalent for now.
- Never delete or weaken tests to make the suite pass; adapt them. Report the full-suite count, which must
  not go below the branch baseline.
