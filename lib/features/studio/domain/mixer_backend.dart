/// Typed Dart face of the two-deck mixer.
///
/// The Rust side lives in `rust/src/api/mixer.rs`. After the integrator runs
/// `flutter_rust_bridge_codegen`, its bindings will appear in
/// `lib/bridge/api/mixer.dart`; a `RustMixerBackend` implementation can then map
/// this interface onto them one to one:
///
/// | Dart (`MixerBackend`) | Rust (`crate::api::mixer`) |
/// | --- | --- |
/// | `start()` | `mixer_start()` |
/// | `stop()` | `mixer_stop()` |
/// | `load(deck, source)` | `mixer_load(deck, source)` |
/// | `play(deck)` | `mixer_play(deck)` |
/// | `pause(deck)` | `mixer_pause(deck)` |
/// | `seek(deck, position)` | `mixer_seek(deck, position.inMilliseconds)` |
/// | `setCue(deck)` | `mixer_set_cue(deck)` |
/// | `jumpToCue(deck)` | `mixer_jump_cue(deck)` |
/// | `setGainDb(deck, db)` | `mixer_set_gain_db(deck, db)` |
/// | `setEq(deck, band, db)` | `mixer_set_eq(deck, band, db)` |
/// | `setKill(deck, band, on)` | `mixer_set_kill(deck, band, on)` |
/// | `setTempo(deck, ratio)` | `mixer_set_tempo(deck, ratio)` |
/// | `sync(deck)` | `mixer_sync(deck)` |
/// | `setCrossfader(value, curve)` | `mixer_set_crossfader(value, curve)` |
/// | `setMasterGainDb(db)` | `mixer_set_master_gain(db)` |
/// | `startRecording(path)` | `mixer_start_recording(path)` |
/// | `stopRecording()` | `mixer_stop_recording()` |
/// | `waveform(deck)` | `mixer_waveform(deck)` |
/// | `snapshot()` | `mixer_snapshot()` |
///
/// The value types below mirror the plain Rust structs and enums; the
/// implementation is the only place that converts between the two. Keeping the
/// contract pure Dart lets the UI be built and tested with a fake backend before
/// the generated code exists.
library;

import 'package:aurora_music/core/models.dart';

/// Which deck a call targets (`DeckId`).
enum MixerDeck { a, b }

/// One of the three EQ bands (`EqBand`).
enum MixerEqBand { low, mid, high }

/// Shape of the crossfader transition (`CrossfadeCurve`).
enum MixerCrossfadeCurve {
  /// Linear fade; the sum of the two gains stays constant.
  linear,

  /// Equal-power fade.
  constantPower,

  /// Hard switch at the centre.
  cut,
}

/// What a load learned about the source (`LoadedTrack`).
class MixerLoadedTrack {
  const MixerLoadedTrack({
    required this.sampleRate,
    this.durationSecs,
    this.bpm,
    this.firstBeatSecs,
  });

  final int sampleRate;
  final double? durationSecs;
  final double? bpm;
  final double? firstBeatSecs;
}

/// One bucket of the waveform overview (`WaveformPoint`).
class MixerWaveformPoint {
  const MixerWaveformPoint({required this.peak, required this.rms});

  final double peak;
  final double rms;
}

/// State of one deck at a point in time (`DeckSnapshot`).
class MixerDeckSnapshot {
  const MixerDeckSnapshot({
    required this.deck,
    required this.loaded,
    required this.playing,
    required this.positionSecs,
    required this.tempo,
    required this.gainDb,
    required this.peak,
    required this.bufferedSecs,
    required this.cueSecs,
    this.durationSecs,
    this.bpm,
    this.firstBeatSecs,
    this.error,
  });

  final MixerDeck deck;
  final bool loaded;
  final bool playing;
  final double positionSecs;
  final double? durationSecs;
  final double? bpm;
  final double? firstBeatSecs;
  final double tempo;
  final double gainDb;
  final double peak;
  final double bufferedSecs;
  final double cueSecs;
  final String? error;
}

/// State of the whole mixer at a point in time (`MixerSnapshot`).
class MixerSnapshot {
  const MixerSnapshot({
    required this.sampleRate,
    required this.deckA,
    required this.deckB,
    required this.crossfader,
    required this.curve,
    required this.masterGainDb,
    required this.peakLeft,
    required this.peakRight,
    required this.recording,
    required this.recordingSecs,
  });

  final int sampleRate;
  final MixerDeckSnapshot deckA;
  final MixerDeckSnapshot deckB;
  final double crossfader;
  final MixerCrossfadeCurve curve;
  final double masterGainDb;
  final double peakLeft;
  final double peakRight;
  final bool recording;
  final double recordingSecs;
}

/// Operations the mixer UI needs from the native engine.
///
/// All methods are cheap unless they return a [Future]; the asynchronous ones
/// touch disk, network or threads and must be awaited.
abstract class MixerBackend {
  /// Opens the default output device. Calling it twice is a no-op.
  Future<void> start();

  /// Stops any recording and closes the output device. Safe to call twice.
  Future<void> stop();

  /// Loads a local path or loopback proxy URL into [deck].
  ///
  /// Remote hosts are rejected by the engine; route streaming audio through the
  /// local proxy first.
  Future<MixerLoadedTrack> load(MixerDeck deck, String source);

  /// Resolves [track] the same way normal playback does and loads it into
  /// [deck]. YouTube media always arrives as a loopback proxy URL; local
  /// files are passed by path.
  Future<MixerLoadedTrack> loadTrack(MixerDeck deck, Track track);

  void play(MixerDeck deck);

  void pause(MixerDeck deck);

  /// Seeks [deck] to [position], clamped to the track duration.
  Future<void> seek(MixerDeck deck, Duration position);

  /// Stores the current position of [deck] as its cue point.
  void setCue(MixerDeck deck);

  /// Seeks [deck] back to its stored cue point.
  Future<void> jumpToCue(MixerDeck deck);

  /// Sets the channel gain in dB (the engine clamps it).
  void setGainDb(MixerDeck deck, double db);

  /// Sets one EQ band gain in dB (the engine clamps it to ±12 dB).
  void setEq(MixerDeck deck, MixerEqBand band, double gainDb);

  /// Kills (mutes) or restores one EQ band.
  void setKill(MixerDeck deck, MixerEqBand band, bool on);

  /// Sets the tempo ratio; the engine only accepts ±8 %.
  void setTempo(MixerDeck deck, double ratio);

  /// Syncs [deck] to the other deck, matching tempo and beat phase.
  Future<void> sync(MixerDeck deck);

  /// Sets the crossfader position (`-1.0` is deck A only, `+1.0` deck B only)
  /// and its curve.
  void setCrossfader(double value, MixerCrossfadeCurve curve);

  /// Sets the master gain in dB (the engine clamps it).
  void setMasterGainDb(double db);

  /// Starts recording the master output to [path] as a stereo float WAV.
  Future<void> startRecording(String path);

  /// Stops the recording and finalises the file. No-op when not recording.
  Future<void> stopRecording();

  /// Waveform overview of the loaded track, or an empty list when idle.
  List<MixerWaveformPoint> waveform(MixerDeck deck);

  /// Cheap snapshot of both decks and the master.
  MixerSnapshot snapshot();
}
