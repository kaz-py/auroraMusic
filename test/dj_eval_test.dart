import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/dj_eval.dart';
import 'package:flutter_test/flutter_test.dart';

DjEvalFixture fixture() {
  final now = DateTime(2026, 10, 20).millisecondsSinceEpoch;
  const genres = ['synthwave', 'rock', 'jazz', 'ambient'];
  return DjEvalFixture(
    nowMs: now,
    tracks: [
      for (var i = 0; i < 40; i++)
        DjEvalTrack(
          track: Track(
            id: 't$i',
            title: 'Song ${i % 7}',
            artist: i == 39 ? 'Vetoed' : 'Artist ${i % 8}',
            genres: [genres[i % genres.length]],
            pageUrl: 'https://youtu.be/t$i',
          ),
          tags: [genres[(i + 1) % genres.length]],
          decade: 1980 + (i % 5) * 10,
        ),
    ],
    history: [
      for (var i = 0; i < 30; i++)
        DjEvalPlay(
          trackId: 't$i',
          atMs: now - i * 60 * 60 * 1000,
          skip: i % 9 == 0 && i > 0,
          fractionHeard: i % 9 == 0 ? 0.1 : 1,
          heardSeconds: i % 9 == 0 ? 10 : 200,
        ),
    ],
    favorites: ['t1', 't2'],
    playlist: ['t10', 't11'],
    dislikes: ['t20'],
    vetoedArtists: ['Vetoed'],
  );
}

void main() {
  test('the offline eval compares v1 and v2 on a fixture', () {
    final report = evaluateDjFixture(fixture());
    expect(report.poolSize, 40);
    expect(report.hiddenCount, 20);
    for (final metrics in [report.v1, report.v2]) {
      expect(metrics.hitRateAt20, inInclusiveRange(0, 1));
      expect(metrics.vetoedArtistShare, inInclusiveRange(0, 1));
      expect(metrics.skippedArtistShare, inInclusiveRange(0, 1));
      expect(metrics.unrelatedShare, inInclusiveRange(0, 1));
      expect(metrics.diversity, inInclusiveRange(0, 1));
    }
    // v2 hard-filters vetoed artists; v1 only penalises them.
    expect(report.v2.vetoedArtistShare, 0);
  });

  test('fixture JSON matches the documented shape', () {
    final parsed = DjEvalFixture.fromJson({
      'now_ms': 1000,
      'tracks': [
        {
          'id': 'a',
          'artist': 'Artist',
          'title': 'Song',
          'genres': ['rock'],
          'tags': ['guitar'],
          'decade': 1990,
        },
      ],
      'history': [
        {'id': 'a', 'at_ms': 900, 'fraction_heard': 0.4, 'skip': true},
      ],
      'favorites': ['a'],
      'vetoed_artists': ['Other'],
    });
    expect(parsed.tracks.single.track.id, 'a');
    expect(parsed.tracks.single.tags, ['guitar']);
    expect(parsed.tracks.single.decade, 1990);
    expect(parsed.history.single.skip, isTrue);
    expect(parsed.favorites, ['a']);
    expect(parsed.vetoedArtists, ['Other']);
  });
}
