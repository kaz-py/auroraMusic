import 'dart:convert';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/dj_feedback.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:flutter_test/flutter_test.dart';

Track song(
  String id, {
  String artist = 'North',
  List<String> genres = const [],
}) => Track(
  id: id,
  title: 'Song $id',
  artist: artist,
  genres: genres,
  pageUrl: 'https://youtu.be/$id',
);

void main() {
  test('dislike and veto survive JSON and are undoable', () {
    final feedback = DjFeedback.empty
        .withDislike(song('a'))
        .withArtistVeto('  North ')
        .withArtistVeto('Other');
    expect(feedback.isDisliked(song('a')), isTrue);
    expect(feedback.isArtistVetoed('north'), isTrue);
    expect(feedback.vetoedArtists, ['North', 'Other']);

    final restored = DjFeedback.fromJson(
      jsonDecode(jsonEncode(feedback.toJson())) as Map<String, dynamic>,
    );
    expect(restored.isDisliked(song('a')), isTrue);
    expect(restored.vetoedArtistKeys, feedback.vetoedArtistKeys);

    final undone = restored
        .withoutDislike(song('a'))
        .withoutArtistVeto('north');
    expect(undone.isDisliked(song('a')), isFalse);
    expect(undone.isArtistVetoed('North'), isFalse);
    expect(undone.vetoedArtists, ['Other']);
  });

  test('canonical aliases count as the same disliked track', () {
    final feedback = DjFeedback.empty.withDislike(
      const Track(
        id: 'stable',
        title: 'Tema',
        artist: 'North',
        pageUrl: 'https://youtu.be/abcdefghijk',
      ),
    );
    const alias = Track(
      id: 'other',
      title: 'Tema',
      artist: 'North',
      pageUrl: 'https://www.youtube.com/watch?v=abcdefghijk&si=share',
    );
    expect(feedback.isDisliked(alias), isTrue);
    expect(feedback.withoutDislike(alias).disliked, isEmpty);
  });

  test('vetoes export the sync-friendly rows', () {
    final feedback = DjFeedback.empty
        .withDislike(song('a'))
        .withArtistVeto('North');
    final rows = feedback.vetoRows();
    expect(rows, hasLength(2));
    expect(rows.every((row) => row['kind'] == 'vetoes'), isTrue);
    expect(rows.any((row) => row['type'] == 'track'), isTrue);
    expect(rows.any((row) => row['type'] == 'artist'), isTrue);
  });

  test('recommendTracks excludes disliked tracks and vetoed artists', () {
    final library = [
      for (var i = 0; i < 8; i++) song('t$i', artist: 'Artist $i'),
    ];
    final parsed = recommendTracks(
      library: library,
      favoriteIds: {'t0'},
      playlists: const [],
      history: const [],
    );
    final picked = parsed.map((item) => item.track.id).toSet();
    expect(picked, isNotEmpty);

    final blocked = parsed.first.track;
    final filtered = recommendTracks(
      library: library,
      favoriteIds: {'t0'},
      playlists: const [],
      history: const [],
      disliked: [blocked],
    );
    expect(filtered.map((item) => item.track.id), isNot(contains(blocked.id)));

    final vetoedArtist = parsed.first.track.artist;
    final vetoed = recommendTracks(
      library: library,
      favoriteIds: {'t0'},
      playlists: const [],
      history: const [],
      vetoedArtists: [vetoedArtist],
    );
    expect(
      vetoed.map((item) => item.track.artist),
      isNot(contains(vetoedArtist)),
    );
  });
}
