import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';

/// Drives the two-deck mixer screen.
///
/// The controller owns the UI-facing deck state (tracks, waveforms, EQ and kill
/// switches) and polls [MixerBackend.snapshot] at roughly 30 Hz. Polling only
/// runs while [active], [visible] and the page is mounted, so a hidden Studio
/// costs nothing.
class StudioController extends ChangeNotifier {
  StudioController({
    required MixerBackend backend,
    required Future<void> Function() pauseMainPlayer,
    required Directory outputDirectory,
    Duration pollInterval = const Duration(milliseconds: 33),
    DateTime Function()? now,
  }) : _backend = backend,
       _pauseMainPlayer = pauseMainPlayer,
       _outputDirectory = outputDirectory,
       _pollInterval = pollInterval,
       _now = now ?? DateTime.now;

  static const minTempoRatio = 0.92;
  static const maxTempoRatio = 1.08;
  static const minGainDb = -12.0;
  static const maxGainDb = 12.0;
  static const crossfaderStep = 0.05;

  final MixerBackend _backend;
  final Future<void> Function() _pauseMainPlayer;
  final Directory _outputDirectory;
  final Duration _pollInterval;
  final DateTime Function() _now;

  MixerSnapshot? _snapshot;
  bool _active = false;
  bool _visible = false;
  bool _starting = false;
  bool _disposed = false;
  int _generation = 0;
  Timer? _pollTimer;
  String? _error;
  String? _recordingPath;
  DateTime? _enteredAt;
  MixerCrossfadeCurve _curve = MixerCrossfadeCurve.linear;

  final _tracks = <MixerDeck, Track?>{MixerDeck.a: null, MixerDeck.b: null};
  final _waveforms = <MixerDeck, List<MixerWaveformPoint>>{
    MixerDeck.a: const [],
    MixerDeck.b: const [],
  };
  final _loading = <MixerDeck, bool>{MixerDeck.a: false, MixerDeck.b: false};
  final _eqGain = <MixerDeck, Map<MixerEqBand, double>>{
    MixerDeck.a: _flatEq(),
    MixerDeck.b: _flatEq(),
  };
  final _kills = <MixerDeck, Map<MixerEqBand, bool>>{
    MixerDeck.a: _flatKills(),
    MixerDeck.b: _flatKills(),
  };

  /// Time since the mixer was opened; zero while it is closed.
  Duration get sessionElapsed => switch (_enteredAt) {
    final at? when _active => _now().difference(at),
    _ => Duration.zero,
  };

  bool get active => _active;
  bool get visible => _visible;
  bool get starting => _starting;
  bool get polling => _pollTimer != null;
  String? get error => _error;
  MixerSnapshot? get snapshot => _snapshot;
  MixerCrossfadeCurve get curve => _curve;
  String? get recordingPath => _recordingPath;
  String get outputDirectoryPath => _outputDirectory.path;

  bool get isRecording => _snapshot?.recording ?? false;
  double get recordingSecs => _snapshot?.recordingSecs ?? 0;
  double get crossfader => _snapshot?.crossfader ?? 0;
  double get masterGainDb => _snapshot?.masterGainDb ?? 0;
  double get peakLeft => _snapshot?.peakLeft ?? 0;
  double get peakRight => _snapshot?.peakRight ?? 0;

  MixerDeckSnapshot? deckState(MixerDeck deck) => switch (deck) {
    MixerDeck.a => _snapshot?.deckA,
    MixerDeck.b => _snapshot?.deckB,
  };

  Track? trackFor(MixerDeck deck) => _tracks[deck];
  bool isLoading(MixerDeck deck) => _loading[deck] ?? false;
  List<MixerWaveformPoint> waveformFor(MixerDeck deck) =>
      _waveforms[deck] ?? const [];
  double eqGain(MixerDeck deck, MixerEqBand band) => _eqGain[deck]?[band] ?? 0;
  bool kill(MixerDeck deck, MixerEqBand band) => _kills[deck]?[band] ?? false;
  double tempoPercent(MixerDeck deck) =>
      ((deckState(deck)?.tempo ?? 1.0) - 1.0) * 100;
  bool isPlaying(MixerDeck deck) => deckState(deck)?.playing ?? false;
  bool isLoaded(MixerDeck deck) => deckState(deck)?.loaded ?? false;

  /// Opens the mixer and pauses the main player. Safe to call twice.
  Future<void> enter() async {
    if (_disposed) return;
    if (_active) {
      setVisible(true);
      return;
    }
    final generation = ++_generation;
    _active = true;
    _enteredAt = _now();
    _starting = true;
    _visible = true;
    _error = null;
    _notify();
    try {
      await _pauseMainPlayer();
    } catch (_) {
      // Playback may already be stopped or unavailable; the mixer still opens.
    }
    if (generation != _generation || _disposed) return;
    try {
      await _backend.start();
      if (generation != _generation || _disposed) {
        unawaited(_backend.stop().catchError((Object _) {}));
        return;
      }
      _refreshSnapshot();
      _startPolling();
    } catch (exception) {
      _active = false;
      _stopPolling();
      _error = _describe(exception, 'No se pudo abrir la salida del Studio.');
    } finally {
      if (generation == _generation) {
        _starting = false;
        _notify();
      }
    }
  }

  /// Polling follows the Studio page visibility.
  void setVisible(bool value) {
    if (_disposed) return;
    _visible = value;
    if (value && _active) {
      _startPolling();
    } else {
      _stopPolling();
    }
  }

  /// Stops recording and closes the mixer. Safe to call twice.
  Future<void> exit() async {
    if (_disposed) return;
    ++_generation;
    _stopPolling();
    _visible = false;
    final wasActive = _active;
    _active = false;
    if (wasActive) {
      try {
        if (isRecording) await _backend.stopRecording();
      } catch (_) {
        // stop() below also tears down an active recording.
      }
      try {
        await _backend.stop();
      } catch (exception) {
        _error = _describe(exception, 'No se pudo cerrar el mezclador.');
      }
    }
    _resetDeckState();
    _notify();
  }

  Future<void> load(MixerDeck deck, Track track) async {
    if (!_active || _disposed) return;
    final generation = _generation;
    _loading[deck] = true;
    _error = null;
    _notify();
    try {
      await _backend.loadTrack(deck, track);
      if (_disposed || generation != _generation || !_active) return;
      _tracks[deck] = track;
      _waveforms[deck] = _backend.waveform(deck);
      _refreshSnapshot();
    } catch (exception) {
      if (generation == _generation) {
        _error = _describe(
          exception,
          'No se pudo cargar «${track.title}» en el deck '
          '${_deckLabel(deck)}.',
        );
      }
    } finally {
      if (generation == _generation) {
        _loading[deck] = false;
        _notify();
      }
    }
  }

  void togglePlay(MixerDeck deck) => _act(() {
    if (isPlaying(deck)) {
      _backend.pause(deck);
    } else {
      _backend.play(deck);
    }
  });

  void setCue(MixerDeck deck) => _act(() => _backend.setCue(deck));

  Future<void> jumpToCue(MixerDeck deck) =>
      _actAsync(() => _backend.jumpToCue(deck));

  Future<void> seek(MixerDeck deck, Duration position) =>
      _actAsync(() => _backend.seek(deck, position));

  void setGainDb(MixerDeck deck, double db) =>
      _act(() => _backend.setGainDb(deck, db.clamp(minGainDb, maxGainDb)));

  void setEq(MixerDeck deck, MixerEqBand band, double gainDb) {
    final value = gainDb.clamp(minGainDb, maxGainDb);
    _eqGain[deck]?[band] = value;
    _act(() => _backend.setEq(deck, band, value));
  }

  void toggleKill(MixerDeck deck, MixerEqBand band) {
    final next = !kill(deck, band);
    _kills[deck]?[band] = next;
    _act(() => _backend.setKill(deck, band, next));
  }

  void setTempoPercent(MixerDeck deck, double percent) {
    final clamped = percent.clamp(
      (minTempoRatio - 1) * 100,
      (maxTempoRatio - 1) * 100,
    );
    _act(() => _backend.setTempo(deck, 1 + clamped / 100));
  }

  Future<void> sync(MixerDeck deck) => _actAsync(() => _backend.sync(deck));

  void setCrossfader(double value) {
    final clamped = value.clamp(-1.0, 1.0);
    _act(() => _backend.setCrossfader(clamped, _curve));
  }

  void nudgeCrossfader(double delta) {
    final clamp = (crossfader + delta).clamp(-1.0, 1.0);
    setCrossfader(clamp);
  }

  void setCurve(MixerCrossfadeCurve curve) {
    _curve = curve;
    _act(() => _backend.setCrossfader(crossfader, curve));
  }

  void setMasterGain(double db) =>
      _act(() => _backend.setMasterGainDb(db.clamp(minGainDb, maxGainDb)));

  Future<void> toggleRecording() async {
    if (!_active || _disposed) return;
    try {
      if (isRecording) {
        await _backend.stopRecording();
      } else {
        await _startRecording();
      }
      _refreshSnapshot();
    } catch (exception) {
      _error = _describe(
        exception,
        isRecording
            ? 'No se pudo detener la grabación.'
            : 'No se pudo iniciar la grabación.',
      );
    }
    _notify();
  }

  Future<void> _startRecording() async {
    await _outputDirectory.create(recursive: true);
    final path = p.join(
      _outputDirectory.path,
      'aurora-studio-${_fileStamp(_now())}.wav',
    );
    await _backend.startRecording(path);
    _recordingPath = path;
  }

  void _act(void Function() action) {
    if (!_active || _disposed) return;
    try {
      action();
      _refreshSnapshot();
    } catch (exception) {
      _error = _describe(exception, 'El mezclador rechazó la acción.');
    }
    _notify();
  }

  Future<void> _actAsync(Future<void> Function() action) async {
    if (!_active || _disposed) return;
    try {
      await action();
      _refreshSnapshot();
    } catch (exception) {
      _error = _describe(exception, 'El mezclador rechazó la acción.');
    }
    _notify();
  }

  void _refreshSnapshot() {
    try {
      _snapshot = _backend.snapshot();
    } catch (exception) {
      _error = _describe(exception, 'No se pudo leer el estado del mezclador.');
    }
  }

  void _startPolling() {
    if (_disposed || _pollTimer != null) return;
    _pollTimer = Timer.periodic(_pollInterval, (_) => _pollOnce());
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _pollOnce() {
    if (_disposed || !_active || !_visible) {
      _stopPolling();
      return;
    }
    try {
      _snapshot = _backend.snapshot();
      _notify();
    } catch (exception) {
      _stopPolling();
      _error = _describe(exception, 'No se pudo leer el estado del mezclador.');
      _notify();
    }
  }

  void _resetDeckState() {
    _snapshot = null;
    _recordingPath = null;
    _enteredAt = null;
    _starting = false;
    _error = null;
    for (final deck in MixerDeck.values) {
      _tracks[deck] = null;
      _waveforms[deck] = const [];
      _loading[deck] = false;
      _eqGain[deck] = _flatEq();
      _kills[deck] = _flatKills();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    _stopPolling();
    if (_active) {
      _active = false;
      unawaited(_backend.stop().catchError((Object _) {}));
    }
    _snapshot = null;
    super.dispose();
  }

  static Map<MixerEqBand, double> _flatEq() => {
    for (final band in MixerEqBand.values) band: 0,
  };

  static Map<MixerEqBand, bool> _flatKills() => {
    for (final band in MixerEqBand.values) band: false,
  };

  static String _deckLabel(MixerDeck deck) => deck == MixerDeck.a ? 'A' : 'B';

  static String _describe(Object exception, [String? context]) {
    final text = exception
        .toString()
        .replaceFirst(RegExp(r'^(Exception|StateError|Bad state):\s*'), '')
        .trim();
    final detail = text.isEmpty ? 'Error del mezclador.' : text;
    return context == null ? detail : '$context $detail';
  }

  static String _fileStamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}'
        '-${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }
}
