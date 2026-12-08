import 'dart:io';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';

/// In-memory mixer used by controller and widget tests.
class FakeMixerBackend implements MixerBackend {
  int startCalls = 0;
  int stopCalls = 0;
  int stopRecordingCalls = 0;
  int snapshotCalls = 0;
  bool failStart = false;
  Object? loadError;
  final loads = <(MixerDeck, Track)>[];
  final playCalls = <MixerDeck>[];
  final pauseCalls = <MixerDeck>[];
  final cueCalls = <MixerDeck>[];
  final jumpCueCalls = <MixerDeck>[];
  final syncCalls = <MixerDeck>[];
  final setEqCalls = <(MixerDeck, MixerEqBand, double)>[];
  final killCalls = <(MixerDeck, MixerEqBand, bool)>[];
  final tempoCalls = <(MixerDeck, double)>[];
  final gainCalls = <(MixerDeck, double)>[];
  final masterCalls = <double>[];
  final crossfaderCalls = <(double, MixerCrossfadeCurve)>[];
  final seekCalls = <(MixerDeck, Duration)>[];
  final waveformCalls = <MixerDeck>[];
  String? recordingPath;
  bool recording = false;
  double recordingSecs = 0;
  double crossfader = 0;
  MixerCrossfadeCurve curve = MixerCrossfadeCurve.linear;
  double masterGainDb = 0;
  double peakLeft = .3;
  double peakRight = .4;
  final decks = <MixerDeck, _FakeDeck>{
    MixerDeck.a: _FakeDeck(MixerDeck.a),
    MixerDeck.b: _FakeDeck(MixerDeck.b),
  };

  @override
  Future<void> start() async {
    startCalls++;
    if (failStart) throw StateError('sin dispositivo');
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    recording = false;
  }

  @override
  Future<MixerLoadedTrack> load(MixerDeck deck, String source) async =>
      const MixerLoadedTrack(sampleRate: 48000);

  @override
  Future<MixerLoadedTrack> loadTrack(MixerDeck deck, Track track) async {
    if (loadError != null) throw loadError!;
    loads.add((deck, track));
    decks[deck]!
      ..loaded = true
      ..durationSecs = track.duration.inSeconds.toDouble()
      ..positionSecs = 0;
    return MixerLoadedTrack(
      sampleRate: 48000,
      durationSecs: track.duration.inSeconds.toDouble(),
      bpm: 124,
      firstBeatSecs: .3,
    );
  }

  @override
  void play(MixerDeck deck) {
    playCalls.add(deck);
    decks[deck]!.playing = true;
  }

  @override
  void pause(MixerDeck deck) {
    pauseCalls.add(deck);
    decks[deck]!.playing = false;
  }

  @override
  void setCue(MixerDeck deck) => cueCalls.add(deck);

  @override
  Future<void> jumpToCue(MixerDeck deck) async => jumpCueCalls.add(deck);

  @override
  Future<void> seek(MixerDeck deck, Duration position) async {
    seekCalls.add((deck, position));
    decks[deck]!.positionSecs = position.inMilliseconds / 1000;
  }

  @override
  void setGainDb(MixerDeck deck, double db) => gainCalls.add((deck, db));

  @override
  void setEq(MixerDeck deck, MixerEqBand band, double gainDb) =>
      setEqCalls.add((deck, band, gainDb));

  @override
  void setKill(MixerDeck deck, MixerEqBand band, bool on) =>
      killCalls.add((deck, band, on));

  @override
  void setTempo(MixerDeck deck, double ratio) => tempoCalls.add((deck, ratio));

  @override
  Future<void> sync(MixerDeck deck) async => syncCalls.add(deck);

  @override
  void setCrossfader(double value, MixerCrossfadeCurve curve) {
    crossfader = value;
    this.curve = curve;
    crossfaderCalls.add((value, curve));
  }

  @override
  void setMasterGainDb(double db) {
    masterGainDb = db;
    masterCalls.add(db);
  }

  @override
  Future<void> startRecording(String path) async {
    recordingPath = path;
    recording = true;
    recordingSecs = 0;
  }

  @override
  Future<void> stopRecording() async {
    stopRecordingCalls++;
    recording = false;
  }

  @override
  List<MixerWaveformPoint> waveform(MixerDeck deck) {
    waveformCalls.add(deck);
    return const [
      MixerWaveformPoint(peak: .4, rms: .2),
      MixerWaveformPoint(peak: .8, rms: .5),
      MixerWaveformPoint(peak: .3, rms: .1),
    ];
  }

  @override
  MixerSnapshot snapshot() {
    snapshotCalls++;
    return MixerSnapshot(
      sampleRate: 48000,
      deckA: decks[MixerDeck.a]!.build(),
      deckB: decks[MixerDeck.b]!.build(),
      crossfader: crossfader,
      curve: curve,
      masterGainDb: masterGainDb,
      peakLeft: peakLeft,
      peakRight: peakRight,
      recording: recording,
      recordingSecs: recordingSecs,
    );
  }
}

class _FakeDeck {
  _FakeDeck(this.deck);

  final MixerDeck deck;
  bool loaded = false;
  bool playing = false;
  double positionSecs = 0;
  double? durationSecs = 180;
  double? bpm = 124;
  double? firstBeatSecs = .3;
  double tempo = 1;
  double gainDb = 0;
  double peak = .3;
  double bufferedSecs = 0;
  double cueSecs = 0;
  String? error;

  MixerDeckSnapshot build() => MixerDeckSnapshot(
    deck: deck,
    loaded: loaded,
    playing: playing,
    positionSecs: positionSecs,
    durationSecs: durationSecs,
    bpm: bpm,
    firstBeatSecs: firstBeatSecs,
    tempo: tempo,
    gainDb: gainDb,
    peak: peak,
    bufferedSecs: bufferedSecs,
    cueSecs: cueSecs,
    error: error,
  );
}

StudioController testStudioController(
  FakeMixerBackend backend, {
  Directory? outputDirectory,
  Duration pollInterval = const Duration(milliseconds: 10),
  Future<void> Function()? pauseMainPlayer,
}) => StudioController(
  backend: backend,
  pauseMainPlayer: pauseMainPlayer ?? () async {},
  outputDirectory: outputDirectory ?? Directory.systemTemp,
  pollInterval: pollInterval,
);

const studioTrackA = Track(
  id: 'a',
  title: 'Luz de luna',
  artist: 'Mare Sol',
  duration: Duration(minutes: 3),
);

const studioTrackB = Track(
  id: 'b',
  title: 'Mar adentro',
  artist: 'Mare Sol',
  duration: Duration(minutes: 4),
);
