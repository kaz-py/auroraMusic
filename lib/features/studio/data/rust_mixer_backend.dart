import 'package:aurora_music/bridge/api/mixer.dart' as rust;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/playback/application/stream_guard.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';

/// [MixerBackend] backed by the generated Rust mixer bindings.
///
/// Only desktop builds expose the mixer, so this class is never constructed on
/// Android. YouTube tracks are resolved through [SourceBackend], which routes
/// them through the loopback `AudioProxy`; [assertNotRawYouTube] is the final
/// choke point before the Rust decoder.
class RustMixerBackend implements MixerBackend {
  const RustMixerBackend({required SourceBackend source}) : _source = source;

  final SourceBackend _source;

  @override
  Future<void> start() => rust.mixerStart();

  @override
  Future<void> stop() => rust.mixerStop();

  @override
  Future<MixerLoadedTrack> load(MixerDeck deck, String source) async {
    assertNotRawYouTube(source);
    final loaded = await rust.mixerLoad(deck: _deck(deck), source: source);
    return MixerLoadedTrack(
      sampleRate: loaded.sampleRate,
      durationSecs: loaded.durationSecs,
      bpm: loaded.bpm,
      firstBeatSecs: loaded.firstBeatSecs,
    );
  }

  @override
  Future<MixerLoadedTrack> loadTrack(MixerDeck deck, Track track) async {
    final resolved = await _source.resolve(track);
    return load(deck, resolved.input);
  }

  @override
  void play(MixerDeck deck) => rust.mixerPlay(deck: _deck(deck));

  @override
  void pause(MixerDeck deck) => rust.mixerPause(deck: _deck(deck));

  @override
  Future<void> seek(MixerDeck deck, Duration position) =>
      rust.mixerSeek(deck: _deck(deck), positionMs: position.inMilliseconds);

  @override
  void setCue(MixerDeck deck) => rust.mixerSetCue(deck: _deck(deck));

  @override
  Future<void> jumpToCue(MixerDeck deck) =>
      rust.mixerJumpCue(deck: _deck(deck));

  @override
  void setGainDb(MixerDeck deck, double db) =>
      rust.mixerSetGainDb(deck: _deck(deck), db: db);

  @override
  void setEq(MixerDeck deck, MixerEqBand band, double gainDb) =>
      rust.mixerSetEq(deck: _deck(deck), band: _band(band), gainDb: gainDb);

  @override
  void setKill(MixerDeck deck, MixerEqBand band, bool on) =>
      rust.mixerSetKill(deck: _deck(deck), band: _band(band), on_: on);

  @override
  void setTempo(MixerDeck deck, double ratio) =>
      rust.mixerSetTempo(deck: _deck(deck), ratio: ratio);

  @override
  Future<void> sync(MixerDeck deck) => rust.mixerSync(deck: _deck(deck));

  @override
  void setCrossfader(double value, MixerCrossfadeCurve curve) =>
      rust.mixerSetCrossfader(value: value, curve: _curve(curve));

  @override
  void setMasterGainDb(double db) => rust.mixerSetMasterGain(db: db);

  @override
  Future<void> startRecording(String path) =>
      rust.mixerStartRecording(path: path);

  @override
  Future<void> stopRecording() => rust.mixerStopRecording();

  @override
  List<MixerWaveformPoint> waveform(MixerDeck deck) => [
    for (final point in rust.mixerWaveform(deck: _deck(deck)))
      MixerWaveformPoint(peak: point.peak, rms: point.rms),
  ];

  @override
  MixerSnapshot snapshot() {
    final snapshot = rust.mixerSnapshot();
    return MixerSnapshot(
      sampleRate: snapshot.sampleRate,
      deckA: _deckSnapshot(snapshot.deckA),
      deckB: _deckSnapshot(snapshot.deckB),
      crossfader: snapshot.crossfader,
      curve: _curveFromRust(snapshot.curve),
      masterGainDb: snapshot.masterGainDb,
      peakLeft: snapshot.peakLeft,
      peakRight: snapshot.peakRight,
      recording: snapshot.recording,
      recordingSecs: snapshot.recordingSecs,
    );
  }

  MixerDeckSnapshot _deckSnapshot(rust.DeckSnapshot deck) => MixerDeckSnapshot(
    deck: _deckFromRust(deck.id),
    loaded: deck.loaded,
    playing: deck.playing,
    positionSecs: deck.positionSecs,
    durationSecs: deck.durationSecs,
    bpm: deck.bpm,
    firstBeatSecs: deck.firstBeatSecs,
    tempo: deck.tempo,
    gainDb: deck.gainDb,
    peak: deck.peak,
    bufferedSecs: deck.bufferedSecs,
    cueSecs: deck.cueSecs,
    error: deck.error,
  );

  static rust.DeckId _deck(MixerDeck deck) => switch (deck) {
    MixerDeck.a => rust.DeckId.a,
    MixerDeck.b => rust.DeckId.b,
  };

  static MixerDeck _deckFromRust(rust.DeckId deck) => switch (deck) {
    rust.DeckId.a => MixerDeck.a,
    rust.DeckId.b => MixerDeck.b,
  };

  static rust.EqBand _band(MixerEqBand band) => switch (band) {
    MixerEqBand.low => rust.EqBand.low,
    MixerEqBand.mid => rust.EqBand.mid,
    MixerEqBand.high => rust.EqBand.high,
  };

  static rust.CrossfadeCurve _curve(MixerCrossfadeCurve curve) =>
      switch (curve) {
        MixerCrossfadeCurve.linear => rust.CrossfadeCurve.linear,
        MixerCrossfadeCurve.constantPower => rust.CrossfadeCurve.constantPower,
        MixerCrossfadeCurve.cut => rust.CrossfadeCurve.cut,
      };

  static MixerCrossfadeCurve _curveFromRust(rust.CrossfadeCurve curve) =>
      switch (curve) {
        rust.CrossfadeCurve.linear => MixerCrossfadeCurve.linear,
        rust.CrossfadeCurve.constantPower => MixerCrossfadeCurve.constantPower,
        rust.CrossfadeCurve.cut => MixerCrossfadeCurve.cut,
      };
}
