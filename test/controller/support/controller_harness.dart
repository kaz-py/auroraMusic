import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

export '../../support/fakes.dart';

class ProgressiveSource extends FakeSource {
  bool supported = true;
  bool? applied;
  int setCalls = 0;

  @override
  bool get supportsExperimentalProgressivePlayback => supported;

  @override
  void setExperimentalProgressivePlayback(bool enabled) {
    applied = enabled;
    setCalls++;
  }
}

class PlaybackTrackingAudio extends FakeAudio {
  int pauseCalls = 0;
  int seekCalls = 0;

  @override
  Future<void> pause() {
    pauseCalls++;
    return super.pause();
  }

  @override
  Future<void> seek(Duration value) {
    seekCalls++;
    return super.seek(value);
  }
}

const first = Track(
  id: 'one',
  title: 'Uno',
  artist: 'Artista',
  pageUrl: 'https://youtu.be/abcdefghijk',
);
const second = Track(
  id: 'two',
  title: 'Dos',
  artist: 'Artista',
  pageUrl: 'https://youtu.be/lmnopqrstuv',
);
const third = Track(
  id: 'three',
  title: 'Tres',
  artist: 'Artista',
  pageUrl: 'https://youtu.be/wxyz1234567',
);

/// Polls [condition] up to 500 ms; fails with the final value if never true.
Future<void> waitFor(bool Function() condition) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(condition(), isTrue);
}

List<Track> djLibrary([int count = 8]) => [
  for (var i = 0; i < count; i++)
    Track(
      id: 'dj-$i',
      title: 'DJ $i',
      artist: 'Artist $i',
      pageUrl: 'https://youtu.be/dj-$i',
    ),
];

Future<(AppController, List<Track>)> controllerWithQueuedRecommendations({
  required bool paused,
}) async {
  final tracks = djLibrary();
  final controller = await createTestController(tracks: tracks);
  await controller.toggleFavorite(tracks.first);
  final queue = [
    tracks.first,
    ...controller.recommendations.map((item) => item.track),
  ];
  await controller.playTrack(tracks.first, context: queue);
  if (paused) await controller.pausePlayback();
  return (controller, queue);
}
