import 'package:aurora_music/features/sources/data/innertube_source.dart';
import 'package:aurora_music/features/playback/application/stream_orchestrator.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/controller_harness.dart';

void main() {
  test(
    'experimental progressive playback defaults off and configures source',
    () async {
      final source = ProgressiveSource();
      final controller = await createTestController(source: source);
      addTearDown(() => closeTestController(controller));

      expect(controller.experimentalProgressivePlayback, isFalse);
      expect(
        controller.preferences.getBool('experimentalProgressivePlayback'),
        isNull,
      );
      expect(source.applied, isFalse);
      expect(source.setCalls, 1);
    },
  );

  test(
    'saved experimental progressive playback is restored on startup',
    () async {
      final source = ProgressiveSource();
      final controller = await createTestController(
        source: source,
        preferences: const {'experimentalProgressivePlayback': true},
      );
      addTearDown(() => closeTestController(controller));

      expect(controller.experimentalProgressivePlayback, isTrue);
      expect(source.applied, isTrue);
    },
  );

  test('audio quality is saved, restored and applied to InnerTube', () async {
    final source = InnerTubeSource(FakeSource());
    final controller = await createTestController(
      source: source,
      preferences: const {'audioQuality': 'normal'},
    );
    addTearDown(() => closeTestController(controller));

    expect(controller.audioQuality, AudioQuality.normal);
    expect(source.audioQuality, AudioQuality.normal);
    controller.setAudioQuality(AudioQuality.saver);
    expect(controller.preferences.getString('audioQuality'), 'saver');
    expect(source.audioQuality, AudioQuality.saver);
  });

  test('changing progressive playback only configures next tracks', () async {
    final source = ProgressiveSource();
    final audio = PlaybackTrackingAudio();
    final controller = await createTestController(
      tracks: [first, second],
      source: source,
      audio: audio,
    );
    addTearDown(() => closeTestController(controller));
    await controller.playTrack(first);
    audio.position = const Duration(seconds: 42);
    final loads = audio.loadCount;
    final pauses = audio.pauseCalls;
    final seeks = audio.seekCalls;

    controller.setExperimentalProgressivePlayback(true);
    await Future<void>.delayed(Duration.zero);

    expect(
      controller.preferences.getBool('experimentalProgressivePlayback'),
      isTrue,
    );
    expect(source.applied, isTrue);
    expect(audio.loadCount, loads);
    expect(audio.pauseCalls, pauses);
    expect(audio.seekCalls, seeks);
    expect(audio.position, const Duration(seconds: 42));
    expect(audio.isPlaying, isTrue);
  });
}
