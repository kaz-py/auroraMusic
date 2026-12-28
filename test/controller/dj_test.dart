import 'dart:async';

import 'package:aurora_music/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/controller_harness.dart';

void main() {
  test(
    'personal DJ refills its queue before the current track finishes',
    () async {
      final tracks = djLibrary();
      final controller = await createTestController(tracks: tracks);
      addTearDown(() => closeTestController(controller));
      await controller.toggleFavorite(tracks.first);
      controller.repeat = RepeatMode.all;
      controller.shuffle = true;
      await controller.startPersonalDj();
      final initialQueue = List.of(controller.queue);
      expect(controller.personalDjActive, isTrue);
      expect(controller.queue.length, 6);

      for (var completion = 0; completion < 4; completion++) {
        final before = controller.currentTrack?.id;
        (controller.audio as FakeAudio).position = controller.audio.duration;
        (controller.audio as FakeAudio).completions.add(null);
        await waitFor(() => controller.currentTrack?.id != before);
      }
      await waitFor(() => controller.queue.length > initialQueue.length);

      // The whole eight-track library becomes reachable, without duplicates.
      expect(controller.queue.length, 8);
      expect(controller.queue.map((t) => t.id).toSet(), hasLength(8));
      expect(controller.repeat, RepeatMode.all);
      expect(controller.shuffle, isTrue);
      expect(controller.audio.isPlaying, isTrue);
    },
  );

  test(
    'starting DJ on a paused track queues recommendations without resuming',
    () async {
      final tracks = djLibrary();
      final controller = await createTestController(tracks: tracks);
      addTearDown(() => closeTestController(controller));
      await controller.playTrack(tracks[0]);
      await controller.pausePlayback();
      final currentId = controller.currentTrack?.id;
      final audio = controller.audio as FakeAudio;
      final loaded = audio.loadCount;

      await controller.startPersonalDj();

      expect(controller.personalDjActive, isTrue);
      expect(controller.currentTrack?.id, currentId);
      expect(controller.audio.isPlaying, isFalse);
      expect(audio.loadCount, loaded);
      expect(controller.queueIndex, 0);
    },
  );

  test('DJ starts over already queued recommendations while playing', () async {
    final (controller, queue) = await controllerWithQueuedRecommendations(
      paused: false,
    );
    addTearDown(() => closeTestController(controller));
    final audio = controller.audio as FakeAudio;
    final loads = audio.loadCount;
    final currentIndex = controller.queueIndex;
    final currentTrack = controller.currentTrack;

    expect(controller.recommendations, isNotEmpty);
    expect(
      controller.recommendations.every(
        (item) => queue.any((track) => track.id == item.track.id),
      ),
      isTrue,
    );
    expect(controller.canStartPersonalDj, isTrue);
    await controller.startPersonalDj();

    expect(controller.personalDjActive, isTrue);
    expect(controller.currentTrack, currentTrack);
    expect(controller.queueIndex, currentIndex);
    expect(
      controller.queue.map((track) => track.id),
      queue.map((track) => track.id),
    );
    expect(audio.loadCount, loads);
    expect(audio.isPlaying, isTrue);
  });

  test('DJ starts over already queued recommendations while paused', () async {
    final (controller, queue) = await controllerWithQueuedRecommendations(
      paused: true,
    );
    addTearDown(() => closeTestController(controller));
    final audio = controller.audio as FakeAudio;
    audio.position = const Duration(seconds: 37);
    final loads = audio.loadCount;
    final currentIndex = controller.queueIndex;
    final currentTrack = controller.currentTrack;

    expect(controller.canStartPersonalDj, isTrue);
    await controller.startPersonalDj();

    expect(controller.personalDjActive, isTrue);
    expect(controller.currentTrack, currentTrack);
    expect(controller.queueIndex, currentIndex);
    expect(
      controller.queue.map((track) => track.id),
      queue.map((track) => track.id),
    );
    expect(audio.loadCount, loads);
    expect(audio.position, const Duration(seconds: 37));
    expect(audio.isPlaying, isFalse);
  });

  test(
    'pausing during a DJ refill keeps it paused after results arrive',
    () async {
      final source = FakeSource()..pendingSearch = Completer<List<Track>>();
      final controller = await createTestController(
        tracks: [first, second, third],
        source: source,
      );
      addTearDown(() => closeTestController(controller));
      await controller.toggleFavorite(first);
      await controller.startPersonalDj(includeDiscovery: true);
      await waitFor(() => source.searchQueries.isNotEmpty);
      await controller.pausePlayback();
      source.pendingSearch!.complete([
        const Track(
          id: 'dj-found',
          title: 'Found',
          artist: 'Artista',
          pageUrl: 'https://youtu.be/dj-found',
        ),
      ]);
      await waitFor(() => controller.queue.length > 2);

      expect(controller.personalDjActive, isTrue);
      expect(controller.audio.isPlaying, isFalse);
      expect(controller.currentTrack?.id, isNotNull);
    },
  );

  test(
    'pause during completion waiting for refill cannot advance or resume',
    () async {
      final source = FakeSource()..pendingSearch = Completer<List<Track>>();
      final controller = await createTestController(
        tracks: [first, second, third],
        source: source,
      );
      addTearDown(() => closeTestController(controller));
      await controller.toggleFavorite(first);
      await controller.startPersonalDj(includeDiscovery: true);
      await waitFor(() => source.searchQueries.isNotEmpty);
      await controller.next();
      final currentId = controller.currentTrack?.id;
      final audio = controller.audio as FakeAudio;
      audio.position = audio.duration;
      audio.completions.add(null);
      await controller.pausePlayback();
      source.pendingSearch!.complete([
        const Track(
          id: 'dj-waiting',
          title: 'Waiting result',
          artist: 'Artista',
          pageUrl: 'https://youtu.be/dj-waiting',
        ),
      ]);
      await waitFor(() => controller.queue.length > 2);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(controller.currentTrack?.id, currentId);
      expect(controller.audio.isPlaying, isFalse);
      expect(controller.queueIndex, 1);
    },
  );

  test(
    'stopping DJ during a refill preserves current playback and ignores results',
    () async {
      final source = FakeSource()..pendingSearch = Completer<List<Track>>();
      final controller = await createTestController(
        tracks: [first, second, third],
        source: source,
      );
      addTearDown(() => closeTestController(controller));
      await controller.toggleFavorite(first);
      await controller.startPersonalDj(includeDiscovery: true);
      await waitFor(() => source.searchQueries.isNotEmpty);
      final queueBefore = List.of(controller.queue);
      final currentBefore = controller.currentTrack?.id;
      controller.stopPersonalDj();
      source.pendingSearch!.complete([
        const Track(
          id: 'dj-found',
          title: 'Found',
          artist: 'Artista',
          pageUrl: 'https://youtu.be/dj-found',
        ),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.personalDjActive, isFalse);
      expect(controller.audio.isPlaying, isTrue);
      expect(controller.currentTrack?.id, currentBefore);
      expect(
        controller.queue.map((track) => track.id),
        queueBefore.map((track) => track.id),
      );
    },
  );

  test('DJ search errors are contained', () async {
    final source = FakeSource()..searchError = StateError('offline');
    final controller = await createTestController(
      tracks: [first, second, third],
      source: source,
    );
    addTearDown(() => closeTestController(controller));
    await controller.toggleFavorite(first);
    await controller.startPersonalDj(includeDiscovery: true);
    await waitFor(() => controller.personalDjError != null);
    expect(controller.audio.isPlaying, isTrue);
    expect(controller.error, isNull);
  });

  test(
    'DJ discovery never repeats a query and uses bounded searches',
    () async {
      final source = FakeSource()
        ..searchMatches = [
          for (var i = 0; i < 6; i++)
            Track(
              id: 'remote-$i',
              title: 'Remote $i',
              artist: 'Remote artist $i',
              pageUrl: 'https://youtu.be/remote-$i',
            ),
        ];
      final tracks = djLibrary();
      final controller = await createTestController(
        tracks: tracks,
        source: source,
      );
      addTearDown(() => closeTestController(controller));
      await controller.toggleFavorite(tracks.first);
      await controller.startPersonalDj(includeDiscovery: true);
      final audio = controller.audio as FakeAudio;

      for (var completion = 0; completion < 12; completion++) {
        if (!controller.audio.isPlaying) break;
        final loadCount = audio.loadCount;
        audio.position = audio.duration;
        audio.completions.add(null);
        await waitFor(
          () => audio.loadCount > loadCount || !controller.audio.isPlaying,
        );
      }

      expect(source.searchQueries.first, 'artist 0 songs');
      expect(
        source.searchQueries.toSet(),
        hasLength(source.searchQueries.length),
      );
      expect(source.searchLimits, everyElement(12));
    },
  );

  test('empty library has no DJ or discovery action', () async {
    final empty = await createTestController();
    addTearDown(() => closeTestController(empty));
    await empty.startPersonalDj();
    await empty.discoverRecommendations();
    expect(empty.canStartPersonalDj, isFalse);
    expect(empty.audio.isPlaying, isFalse);
    expect((empty.source as FakeSource).searchQueries, isEmpty);
  });
}
