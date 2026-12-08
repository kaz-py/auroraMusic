import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/studio/domain/mixer_backend.dart';

import 'studio_fakes.dart';

void main() {
  test(
    'entering pauses the main player and polls only while visible',
    () async {
      var paused = 0;
      final backend = FakeMixerBackend();
      final controller = testStudioController(
        backend,
        pauseMainPlayer: () async => paused++,
      );
      addTearDown(controller.dispose);

      await controller.enter();
      expect(paused, 1);
      expect(backend.startCalls, 1);
      expect(controller.active, isTrue);
      expect(controller.polling, isTrue);
      expect(controller.snapshot, isNotNull);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      final beforeHide = backend.snapshotCalls;
      expect(beforeHide, greaterThan(1));

      controller.setVisible(false);
      expect(controller.polling, isFalse);
      final hidden = backend.snapshotCalls;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(backend.snapshotCalls, hidden);

      controller.setVisible(true);
      expect(controller.polling, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(backend.snapshotCalls, greaterThan(hidden));

      await controller.exit();
      expect(controller.active, isFalse);
      expect(controller.polling, isFalse);
      expect(backend.stopCalls, 1);
    },
  );

  test('start failure leaves a Spanish error and no polling', () async {
    final backend = FakeMixerBackend()..failStart = true;
    final controller = testStudioController(backend);
    addTearDown(controller.dispose);

    await controller.enter();
    expect(controller.active, isFalse);
    expect(controller.polling, isFalse);
    expect(controller.error, contains('No se pudo abrir la salida'));
    expect(controller.error, contains('sin dispositivo'));
  });

  test('loading a track stores it with its waveform on the deck', () async {
    final backend = FakeMixerBackend();
    final controller = testStudioController(backend);
    addTearDown(controller.dispose);
    await controller.enter();

    await controller.load(MixerDeck.a, studioTrackA);

    expect(backend.loads.single.$1, MixerDeck.a);
    expect(backend.loads.single.$2.id, studioTrackA.id);
    expect(controller.trackFor(MixerDeck.a)?.id, studioTrackA.id);
    expect(controller.waveformFor(MixerDeck.a), hasLength(3));
    expect(controller.isLoaded(MixerDeck.a), isTrue);
    expect(controller.isLoading(MixerDeck.a), isFalse);
  });

  test('load errors are reported in Spanish without losing the deck', () async {
    final backend = FakeMixerBackend()
      ..loadError = StateError('archivo no disponible');
    final controller = testStudioController(backend);
    addTearDown(controller.dispose);
    await controller.enter();

    await controller.load(MixerDeck.b, studioTrackB);

    expect(controller.trackFor(MixerDeck.b), isNull);
    expect(controller.error, contains('No se pudo cargar'));
    expect(controller.error, contains('archivo no disponible'));
    expect(controller.isLoading(MixerDeck.b), isFalse);
  });

  test('mixer actions reach the backend and update local state', () async {
    final backend = FakeMixerBackend();
    final controller = testStudioController(backend);
    addTearDown(controller.dispose);
    await controller.enter();

    controller.togglePlay(MixerDeck.a);
    expect(backend.playCalls, [MixerDeck.a]);
    controller.togglePlay(MixerDeck.a);
    expect(backend.pauseCalls, [MixerDeck.a]);

    controller.setCue(MixerDeck.a);
    controller.setEq(MixerDeck.b, MixerEqBand.mid, 4);
    controller.toggleKill(MixerDeck.b, MixerEqBand.high);
    controller.setTempoPercent(MixerDeck.a, 12);
    controller.nudgeCrossfader(.2);
    controller.setMasterGain(-3);
    controller.setCurve(MixerCrossfadeCurve.cut);

    expect(backend.cueCalls, [MixerDeck.a]);
    expect(backend.setEqCalls.single.$2, MixerEqBand.mid);
    expect(controller.eqGain(MixerDeck.b, MixerEqBand.mid), 4);
    expect(backend.killCalls.single.$3, isTrue);
    expect(controller.kill(MixerDeck.b, MixerEqBand.high), isTrue);
    expect(backend.tempoCalls.single.$2, closeTo(1.08, .0001));
    expect(backend.crossfaderCalls.last.$1, closeTo(.2, .0001));
    expect(backend.masterCalls.single, -3);
    expect(controller.curve, MixerCrossfadeCurve.cut);
    expect(backend.crossfaderCalls.last.$2, MixerCrossfadeCurve.cut);
  });

  test('recording writes a WAV path and exit stops recording first', () async {
    final directory = await Directory.systemTemp.createTemp('studio-record');
    addTearDown(() => directory.delete(recursive: true));
    final backend = FakeMixerBackend();
    final controller = testStudioController(
      backend,
      outputDirectory: directory,
    );
    addTearDown(controller.dispose);
    await controller.enter();

    await controller.toggleRecording();

    expect(backend.recording, isTrue);
    expect(controller.isRecording, isTrue);
    expect(controller.recordingPath, endsWith('.wav'));
    expect(controller.recordingPath, startsWith(directory.path));

    await controller.exit();
    expect(backend.stopRecordingCalls, 1);
    expect(backend.stopCalls, 1);
    expect(controller.isRecording, isFalse);
    expect(controller.recordingPath, isNull);
  });

  test('dispose stops an active mixer without notifying twice', () async {
    final backend = FakeMixerBackend();
    final controller = testStudioController(backend);
    await controller.enter();
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(backend.stopCalls, 1);
  });
}
