import 'dart:async';

import 'package:aurora_music/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/controller_harness.dart';

void main() {
  test('a short completed track counts, a failed open does not', () async {
    final audio = FakeAudio()..duration = const Duration(seconds: 3);
    final source = FakeSource();
    final c = await createTestController(
      audio: audio,
      source: source,
      tracks: [first, second],
    );
    addTearDown(() => closeTestController(c));
    await c.playTrack(first, context: [first, second]);
    audio.position = audio.duration;
    audio.completions.add(null);
    await waitFor(() => c.currentTrack?.id == second.id);
    final failed = Completer<ResolvedAudio>()
      ..future.ignore()
      ..completeError(StateError('offline'));
    source.pendingResolves[third.id] = failed;
    await c.playTrack(third, context: [third]);
    expect(
      (await c.database.readListens('', top: false)).map((r) => r.track.id),
      [first.id],
    );
  });
  test(
    'only confirmed plays count across skips, pause and completion',
    () async {
      final audio = FakeAudio();
      final c = await createTestController(audio: audio);
      addTearDown(() => closeTestController(c));
      await c.playTrack(third, context: [third]);
      audio.advanceTo(const Duration(seconds: 4));
      for (final song in [first, second, first]) {
        await c.playTrack(song, context: [song]);
        audio.advanceTo(const Duration(seconds: 5));
        await audio.pause();
        await audio.play();
        audio.advanceTo(const Duration(seconds: 6));
      }
      final recent = await c.database.readListens('', top: false);
      expect(recent, hasLength(3));
      expect(
        (await c.database.readListens(
          '',
          top: true,
        )).map((r) => (r.track.id, r.plays)),
        [('one', 2), ('two', 1)],
      );
      expect(await c.database.readHistory(), hasLength(2));
    },
  );
  test(
    'queue advances, previous restarts, and reorder preserves playing item',
    () async {
      final controller = await createTestController();
      addTearDown(() => closeTestController(controller));
      await controller.playTrack(first, context: [first, second, third]);
      await controller.next();
      expect(controller.currentTrack?.id, second.id);
      await controller.reorderQueue(1, 3);
      expect(controller.queueIndex, 2);
      expect(controller.currentTrack?.id, second.id);
      (controller.audio as FakeAudio).position = const Duration(seconds: 15);
      await controller.previous();
      expect(controller.audio.position, Duration.zero);
      expect(controller.currentTrack?.id, second.id);
      await controller.next();
      expect(controller.audio.isPlaying, isFalse);
    },
  );

  test(
    'early completion after seeking or a truncated stream does not advance',
    () async {
      final controller = await createTestController(tracks: [first, second]);
      addTearDown(() => closeTestController(controller));
      await controller.playTrack(first, context: [first, second]);
      final audio = controller.audio as FakeAudio;
      audio.position = const Duration(seconds: 30);
      audio.completions.add(null);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.currentTrack?.id, first.id);

      audio.position = audio.duration;
      audio.completions.add(null);
      await waitFor(() => controller.currentTrack?.id == second.id);
    },
  );

  test('completion within the engine tolerance still advances', () async {
    final controller = await createTestController(tracks: [first, second]);
    addTearDown(() => closeTestController(controller));
    await controller.playTrack(first, context: [first, second]);
    final audio = controller.audio as FakeAudio;
    audio.position = audio.duration - const Duration(milliseconds: 900);
    audio.completions.add(null);
    await waitFor(() => controller.currentTrack?.id == second.id);
  });

  test(
    'shuffle keeps skipping failing tracks while some remain unplayed',
    () async {
      Completer<ResolvedAudio> failing() => Completer<ResolvedAudio>()
        ..future.ignore()
        ..completeError(StateError('boom'));
      final source = FakeSource()
        ..pendingResolves['two'] = failing()
        ..pendingResolves['three'] = failing();
      final controller = await createTestController(
        source: source,
        tracks: [first, second, third],
      );
      addTearDown(() => closeTestController(controller));
      await controller.playTrack(first, context: [first, second, third]);
      controller.shuffle = true;
      final audio = controller.audio as FakeAudio;
      audio.position = audio.duration;
      audio.completions.add(null);
      // Whichever fails first (even at the last index), the other is tried.
      await waitFor(
        () =>
            source.resolved.contains('two') &&
            source.resolved.contains('three'),
      );
    },
  );

  test('older extraction cannot replace a newer selected track', () async {
    final source = FakeSource();
    source.pendingResolves['one'] = Completer<ResolvedAudio>();
    final controller = await createTestController(source: source);
    addTearDown(() => closeTestController(controller));
    final original = controller.playTrack(first);
    while (!source.resolved.contains('one')) {
      await Future<void>.delayed(Duration.zero);
    }
    await controller.playTrack(second);
    source.pendingResolves['one']!.complete(
      const ResolvedAudio(input: 'https://example.test/old'),
    );
    await original;
    expect(controller.currentTrack?.id, second.id);
    expect((controller.audio as FakeAudio).loaded?.input, contains('two'));
  });

  test(
    'expired remote audio is re-extracted once and resumes position',
    () async {
      final source = FakeSource()..expiredStream = true;
      final audio = FakeAudio();
      final controller = await createTestController(
        source: source,
        audio: audio,
      );
      addTearDown(() => closeTestController(controller));
      await controller.playTrack(first);
      audio.position = const Duration(seconds: 27);
      audio.lastError = 'HTTP 403 Forbidden';
      audio.notifyListeners();
      while (controller.busy) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(source.resolved, ['one', 'one']);
      expect(audio.position, const Duration(seconds: 27));
      audio.lastError = 'HTTP 403 Forbidden';
      audio.notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(source.resolved.length, 2);
    },
  );

  test(
    '429 stops playback recovery even when the cached URL expired',
    () async {
      final source = FakeSource()..expiredStream = true;
      final audio = FakeAudio();
      final controller = await createTestController(
        source: source,
        audio: audio,
      );
      addTearDown(() => closeTestController(controller));
      await controller.playTrack(first);
      audio.lastError = 'HTTP 429 Too Many Requests';
      audio.notifyListeners();
      expect(source.resolved, ['one']);
      expect(source.playbackFailures, ['HTTP 429 Too Many Requests']);
      expect(controller.busy, false);
    },
  );

  test(
    'a proxy 410 while opening the stream re-resolves once and plays',
    () async {
      final source = FakeSource();
      final audio = FakeAudio()
        ..loadErrors.add(
          StateError(
            '[in#0 @ 000001] Error opening input: Server returned 4XX Client '
            'Error, but not one of 40{0,1,3,4}',
          ),
        );
      final controller = await createTestController(
        source: source,
        audio: audio,
      );
      addTearDown(() => closeTestController(controller));
      await controller.playTrack(first);
      expect(source.resolved, ['one', 'one']);
      expect(audio.loadCount, 1);
      expect(controller.error, isNull);
      expect(audio.isPlaying, true);
    },
  );

  test('the open retry happens once and only for stream errors', () async {
    final source = FakeSource();
    final audio = FakeAudio()
      ..loadErrors.addAll([
        StateError(
          'Server returned 4XX Client Error, but not one of 40{0,1,3,4}',
        ),
        StateError(
          'Server returned 4XX Client Error, but not one of 40{0,1,3,4}',
        ),
      ]);
    final controller = await createTestController(source: source, audio: audio);
    addTearDown(() => closeTestController(controller));
    await controller.playTrack(first);
    expect(source.resolved, ['one', 'one']);
    expect(controller.error, contains('4XX'));
    audio.loadErrors.add(StateError('Formato de audio no compatible'));
    await controller.playTrack(first);
    expect(source.resolved, ['one', 'one', 'one']);
  });

  test('status digits in an audio path never report a YouTube block', () async {
    final source = FakeSource();
    final audio = FakeAudio();
    final controller = await createTestController(source: source, audio: audio);
    addTearDown(() => closeTestController(controller));
    await controller.playTrack(first);
    audio.lastError = 'Cannot inspect audio403.webm';
    audio.notifyListeners();
    expect(source.playbackFailures, isEmpty);
    expect(source.resolved, ['one']);
    expect(controller.error, 'Cannot inspect audio403.webm');
  });

  test(
    'session restores paused with saved position and no network access',
    () async {
      final source = FakeSource();
      final controller = await createTestController(
        source: source,
        tracks: [first, second],
        preferences: {
          'queue': ['one', 'two'],
          'queueIndex': 1,
          'position': 42000,
        },
      );
      addTearDown(() => closeTestController(controller));
      expect(controller.currentTrack?.id, 'two');
      expect(controller.audio.isPlaying, isFalse);
      expect(source.resolved, isEmpty);
      await controller.persistSession();
      expect(controller.preferences.getInt('position'), 42000);
      await controller.togglePlayback();
      expect(controller.audio.position, const Duration(seconds: 42));
    },
  );

  test(
    'reordering duplicate queue entries preserves the selected occurrence',
    () async {
      final controller = await createTestController(
        tracks: [first, second],
        preferences: {
          'queue': ['one', 'one', 'two'],
          'queueIndex': 1,
          'position': 42000,
        },
      );
      addTearDown(() => closeTestController(controller));
      await controller.reorderQueue(2, 0);
      expect(controller.queueIndex, 2);
      expect(controller.currentTrack?.id, 'one');
      await controller.playQueueAt(2);
      expect(controller.queueIndex, 2);
      expect(controller.audio.position, Duration.zero);
      await controller.removeFromQueue(2);
      expect(controller.audio.position, Duration.zero);
    },
  );
}
