# Wave 2 shared rules (read with COMMON.md)

The codebase now uses `lib/features/<feature>/{domain,data,application,presentation}` (+ `lib/app/`
composition root, `lib/core/`, `lib/shared/`). Guards in `test/architecture/` enforce ≤ 800 lines and
layer rules (domain: pure Dart; application must not import presentation; presentation must not import
another feature's data; features must not import another feature's presentation except shell/app).
New code must respect them; do NOT add entries to `test/architecture/layer_allowlist.dart` (the list may
only shrink; if you fix an existing violation, remove its entry).

Several workers run in parallel. Shared files you may touch ONLY in the way described:
- `lib/app/app_controller.dart`: add your new public delegations in ONE contiguous block with a
  `// --- <your feature> ---` comment at the end of the class; touch nothing else in it.
- `lib/app/app_context.dart` / `app_state.dart`: add fields only in one block with the same comment.
- `pubspec.yaml`: only the packages your brief names.
- Anything under another worker's owned paths: not at all.
User-facing strings are Spanish (es-419, same tone as the app). Code, comments, test names: English.
Widget tests for new UI must cover a narrow phone layout (360×740) and text scale 1.3, and pass
`flutter test test/ui_guard` (quick tier).
Acceptance for everyone: `flutter analyze` clean, full `flutter test` green (currently 1773 pass, 0 fail),
plus your own new tests.
