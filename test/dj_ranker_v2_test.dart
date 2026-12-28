import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_ranker_v2.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/reco_keys.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:flutter_test/flutter_test.dart';

Track song(
  String id, {
  String artist = 'North',
  List<String> genres = const ['rock'],
  String? album,
}) => Track(
  id: id,
  title: 'Song $id',
  artist: artist,
  album: album,
  genres: genres,
  pageUrl: 'https://youtu.be/$id',
);

DjV2Candidate candidate(Track track, {double coherence = 1}) => DjV2Candidate(
  DjCandidate(track, '', prior: 0.5, library: true),
  CoherenceResult(coherence, ''),
);

void main() {
  final library = [
    for (var i = 0; i < 8; i++) song('t$i', artist: 'Artist $i'),
  ];

  test('v2 excludes vetoed artists, dislikes and recent keys', () {
    final ranker = DjRankerV2();
    final stats = ranker.tokenStats(library);
    final signals = DjTasteSignals(
      favorites: [library[0]],
      vetoedArtists: ['Artist 1'],
    );
    final result = ranker.rank(
      candidates: [for (final track in library) candidate(track)],
      profile: ranker.profile(
        signals,
        stats,
        known: {for (final track in library) track.id: track},
      ),
      tokenStats: stats,
      limit: 8,
      dislikedKeys: recommendationTrackKeys(library[2]),
      recentKeys: recommendationTrackKeys(library[3]),
      coherenceThreshold: 0,
    );
    final ids = result.picks.map((pick) => pick.track.id).toSet();
    expect(ids, isNot(contains('t1')));
    expect(ids, isNot(contains('t2')));
    expect(ids, isNot(contains('t3')));
    expect(
      result.picks.every((pick) => pick.item.coherence.score == 1),
      isTrue,
    );
  });

  test('needs_more is reported when the caps cannot fill the limit', () {
    final sameArtist = [
      for (var i = 0; i < 5; i++) song('a$i', artist: 'Only'),
    ];
    final ranker = DjRankerV2();
    final stats = ranker.tokenStats(sameArtist);
    final result = ranker.rank(
      candidates: [for (final track in sameArtist) candidate(track)],
      profile: ranker.profile(
        DjTasteSignals(favorites: [song('fav')]),
        stats,
        known: const {},
      ),
      tokenStats: stats,
      limit: 5,
      coherenceThreshold: 0,
    );
    expect(result.picks, hasLength(2));
    expect(result.needsMore, isTrue);
  });

  test('opening the caps lets a library fill the batch', () {
    final sameArtist = [
      for (var i = 0; i < 5; i++) song('a$i', artist: 'Only'),
    ];
    final ranker = DjRankerV2();
    final stats = ranker.tokenStats(sameArtist);
    final result = ranker.rank(
      candidates: [for (final track in sameArtist) candidate(track)],
      profile: ranker.profile(
        DjTasteSignals(favorites: [song('fav')]),
        stats,
        known: const {},
      ),
      tokenStats: stats,
      limit: 5,
      perArtistCap: 0,
      perGenreCap: 0,
      coherenceThreshold: 0,
    );
    expect(result.picks, hasLength(5));
    expect(result.needsMore, isFalse);
  });

  test(
    'needs_more refills from the sources without unrelated filler',
    () async {
      var calls = 0;
      final api = SuggestionsApi(
        exploration: 0,
        sources: [
          RecSource(RecBucket.similar, (ctx, want) async {
            calls++;
            if (calls == 1) {
              return [DjCandidate(song('r0', artist: 'Related 0'), '')];
            }
            return [
              for (var i = 0; i < 4; i++)
                DjCandidate(
                  song('r${calls + i}', artist: 'Related ${calls + i}'),
                  '',
                ),
              DjCandidate(
                song('z0', artist: 'Unrelated', genres: const []),
                '',
              ),
            ];
          }),
        ],
      );
      final profile = buildTasteProfile(
        favorites: [song('fav', artist: 'North')],
        playlistTracks: const [],
        history: const [],
        events: const [],
        known: const {},
        now: DateTime(2026),
      );
      final out = await api.getSuggestions(
        SessionContext(
          participants: [ParticipantTaste('self', profile)],
          limit: 5,
          seed: 1,
        ),
      );
      expect(calls, 2, reason: 'v2 asked for more candidates');
      expect(api.lastDiagnostics.ladder, contains('fuentes x3'));
      expect(out, hasLength(5));
      expect(out.map((s) => s.track.artist), isNot(contains('Unrelated')));
      expect(out.every((s) => s.comment.isNotEmpty), isTrue);
    },
  );

  test('SuggestionsApi reports the v2 ranker and honours the veto', () async {
    final profile = buildTasteProfile(
      favorites: [song('fav', artist: 'North')],
      playlistTracks: const [],
      history: const [],
      events: const [],
      known: const {},
      now: DateTime(2026),
      vetoedArtists: ['Artist 1'],
    );
    final api = SuggestionsApi(exploration: 0);
    final out = await api.getSuggestions(
      SessionContext(
        participants: [ParticipantTaste('self', profile)],
        library: [
          for (final track in library) song(track.id, artist: track.artist),
        ],
        limit: 8,
        seed: 1,
      ),
    );
    expect(api.lastDiagnostics.ranker, 'v2');
    expect(out.map((s) => s.track.id), isNot(contains('t1')));
    expect(out.every((s) => s.track.artist != 'Artist 1'), isTrue);
    for (var i = 0; i < out.length; i++) {
      expect(out[i].coherence, inInclusiveRange(0, 1));
      expect(out[i].coherenceReason, isNotEmpty);
      expect(out[i].forParticipant, out.isEmpty ? null : 'self');
      expect(out[i].comment, isNotEmpty);
      if (i > 0) {
        expect(out[i].track.id, isNot(out[i - 1].track.id));
      }
    }
  });
}
