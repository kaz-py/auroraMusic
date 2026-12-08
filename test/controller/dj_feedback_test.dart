import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/dj_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/controller_harness.dart';

Track song(int i) => Track(
  id: 't$i',
  title: 'Song $i',
  artist: 'Artist $i',
  pageUrl: 'https://youtu.be/t$i',
  duration: const Duration(minutes: 3),
);

void main() {
  test('dislike is persisted and excludes the track forever', () async {
    final tracks = [for (var i = 0; i < 10; i++) song(i)];
    final controller = await createTestController(tracks: tracks);
    addTearDown(() => closeTestController(controller));
    await controller.toggleFavorite(tracks.first);
    final target = controller.recommendations.first.track;

    await controller.dislikeTrack(target);
    expect(controller.dislikedTracks.map((t) => t.id), contains(target.id));
    expect(
      controller.recommendations.map((item) => item.track.id),
      isNot(contains(target.id)),
    );
    final saved = controller.preferences.getString('djFeedback');
    expect(saved, isNotNull);

    await controller.undoDislike(target);
    expect(controller.dislikedTracks, isEmpty);
    expect(
      controller.recommendations.map((item) => item.track.id),
      contains(target.id),
    );
  });

  test(
    'artist veto excludes all of its tracks and undo restores them',
    () async {
      final tracks = [for (var i = 0; i < 10; i++) song(i)];
      final controller = await createTestController(tracks: tracks);
      addTearDown(() => closeTestController(controller));
      await controller.toggleFavorite(tracks.first);
      final target = controller.recommendations.first.track;

      await controller.vetoArtist(target.artist);
      expect(controller.vetoedArtists, contains(target.artist));
      expect(
        controller.recommendations.map((item) => item.track.artist),
        isNot(contains(target.artist)),
      );

      await controller.undoVetoArtist(target.artist);
      expect(controller.vetoedArtists, isEmpty);
      expect(
        controller.recommendations.map((item) => item.track.artist),
        contains(target.artist),
      );
    },
  );

  test('feedback is restored on startup', () async {
    final tracks = [song(0), song(1)];
    final first = await createTestController(tracks: tracks);
    await first.toggleFavorite(tracks.first);
    final target = first.recommendations.first.track;
    await first.dislikeTrack(target);
    await first.vetoArtist('Artist 1');
    final prefs = first.preferences.getString('djFeedback')!;
    await closeTestController(first);

    final restored = await createTestController(
      tracks: tracks,
      preferences: {'djFeedback': prefs},
    );
    addTearDown(() => closeTestController(restored));
    expect(restored.dislikedTracks.map((t) => t.id), contains(target.id));
    expect(restored.vetoedArtists, contains('Artist 1'));
    expect(restored.djVetoRows.every((row) => row['kind'] == 'vetoes'), isTrue);
  });

  test('mid-track skips record the fraction heard', () async {
    final tracks = [song(0), song(1)];
    final controller = await createTestController(tracks: tracks);
    addTearDown(() => closeTestController(controller));
    final audio = controller.audio as FakeAudio;
    await controller.playTrack(tracks[0], context: tracks);
    audio.position = const Duration(seconds: 90); // 50 % of a 3:00 track
    await controller.next();

    final event = controller.djEvents.last;
    expect(event.signal, DjSignal.skip);
    expect(event.trackId, tracks[0].id);
    expect(event.fractionHeard, closeTo(0.5, 0.01));
    expect(event.heardSeconds, closeTo(90, 0.5));
    // The new v2 event format round-trips the fraction.
    final decoded = DjEvent.decode(event.encode())!;
    expect(decoded.fractionHeard, closeTo(0.5, 0.01));
    expect(controller.preferences.getStringList('djEvents'), isNotEmpty);
  });

  test('skipped plays do not count as positive history', () async {
    final tracks = [song(0), song(1), song(2)];
    final controller = await createTestController(tracks: tracks);
    addTearDown(() => closeTestController(controller));
    await controller.playTrack(tracks[0], context: tracks);
    final audio = controller.audio as FakeAudio;
    audio.position = const Duration(seconds: 20);
    await controller.next();

    final profile = controller.selfTaste.profile;
    expect(profile.signals, isNotNull);
    expect(profile.signals!.history.map((t) => t.id), isNot(contains('t0')));
  });

  test('saved seed artists personalize the profile', () async {
    final tracks = [for (var i = 0; i < 6; i++) song(i)];
    final controller = await createTestController(tracks: tracks);
    addTearDown(() => closeTestController(controller));
    expect(controller.djNeedsColdStart, isTrue);
    await controller.setDjSeedArtists(['Artist 2', 'Artist 3']);
    expect(controller.djNeedsColdStart, isFalse);
    expect(controller.djSeedArtists, ['Artist 2', 'Artist 3']);
    expect(controller.preferences.getStringList('djSeedArtists'), [
      'Artist 2',
      'Artist 3',
    ]);
  });

  test('DjFeedback persists at most the configured number of dislikes', () {
    final feedback = [
      for (var i = 0; i < DjFeedback.maxDisliked + 10; i++) song(i),
    ].fold(DjFeedback.empty, (value, track) => value.withDislike(track));
    expect(feedback.disliked, hasLength(DjFeedback.maxDisliked));
    expect(feedback.isDisliked(song(0)), isFalse);
    expect(feedback.isDisliked(song(DjFeedback.maxDisliked + 9)), isTrue);
  });
}
