# Task P5-UI — Studio: live two-deck mixer screen

Owned: `lib/features/studio/**` (except files other briefs name), new files, their tests, and the
navigation entry: you may add a «Studio» destination in `lib/features/shell/presentation/shell_nav.dart`
/ `shell_sections.dart` and the page dispatch in `shell_page_host.dart` (only those lines).
The generated bridge is in `lib/bridge/api/mixer.dart`; the interface `MixerBackend` is in
`lib/features/studio/domain/mixer_backend.dart` (adjust it to match the generated API if needed).

Do:
1. `data/rust_mixer_backend.dart`: implements `MixerBackend` with the generated functions. YouTube
   tracks must be loaded through the existing local `AudioProxy` URL (resolve the track the same way
   playback does; never pass a googlevideo URL — `stream_guard.dart` must accept it). Local files by path.
   Desktop only (Windows/Linux); on Android the Studio entry is hidden.
2. `application/studio_controller.dart` (ChangeNotifier): deck state, polling `mixerSnapshot` at ~30 Hz
   only while the Studio page is visible, load/play/cue/seek/gain/EQ/kill/tempo/sync/crossfader/master/
   record actions, error states in Spanish. When the Studio starts it pauses the main player; leaving
   the Studio stops the mixer (confirm if recording).
3. Presentation: two decks (cover, title/artist, waveform overview with playhead + cue, BPM, tempo ±8 %,
   SYNC, play/cue, gain, 3-band EQ with kill), center crossfader with curve selector, master, REC with
   elapsed time and save location, bottom browser to load from library/search into A or B. One shared
   layout with per-theme styling through the existing theme tokens (Atelier, Modern, Brasa, Slush);
   Modern: no surface backgrounds, thin borders only. Keyboard: Space play A, Enter play B, ←/→ nudge
   crossfader, Q/W cue A/B.
Tests with a fake `MixerBackend`: controller state machine, polling starts/stops with visibility, record
confirm, Android hides entry, UI at desktop 1440×900 and 1024×700 + text scale 1.3 (no overflow).
