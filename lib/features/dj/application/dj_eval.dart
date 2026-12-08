import 'dart:typed_data';

import 'package:aurora_music/bridge/api/dj.dart' as rust;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_embedding_v2.dart';
import 'package:aurora_music/features/dj/application/dj_ranker_v2.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/dj_types.dart';
import 'package:aurora_music/features/dj/application/reco_keys.dart';

/// One track in an evaluation fixture.
class DjEvalTrack {
  const DjEvalTrack({required this.track, this.tags = const [], this.decade});
  final Track track;
  final List<String> tags;
  final int? decade;
}

/// One playback in an evaluation fixture.
class DjEvalPlay {
  const DjEvalPlay({
    required this.trackId,
    required this.atMs,
    this.skip = false,
    this.heardSeconds = 0,
    this.fractionHeard = 0,
  });
  final String trackId;
  final int atMs;
  final bool skip;
  final double heardSeconds;
  final double fractionHeard;
}

/// Minimal, JSON-compatible fixture (same shape as the Rust eval fixture).
class DjEvalFixture {
  const DjEvalFixture({
    required this.nowMs,
    required this.tracks,
    this.history = const [],
    this.favorites = const [],
    this.playlist = const [],
    this.dislikes = const [],
    this.vetoedArtists = const [],
  });

  final int nowMs;
  final List<DjEvalTrack> tracks;
  final List<DjEvalPlay> history;
  final List<String> favorites;
  final List<String> playlist;
  final List<String> dislikes;
  final List<String> vetoedArtists;

  factory DjEvalFixture.fromJson(Map<String, dynamic> json) => DjEvalFixture(
    nowMs:
        (json['now_ms'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch,
    tracks: [
      for (final raw in (json['tracks'] as List? ?? const []))
        if (raw is Map<String, dynamic>)
          DjEvalTrack(
            track: Track(
              id: '${raw['id']}',
              title: '${raw['title'] ?? raw['id']}',
              artist: '${raw['artist'] ?? ''}',
              album: raw['album'] as String?,
              genres: [
                for (final genre in (raw['genres'] as List? ?? const []))
                  '$genre',
              ],
              pageUrl: 'https://youtu.be/${raw['id']}',
            ),
            tags: [
              for (final tag in (raw['tags'] as List? ?? const [])) '$tag',
            ],
            decade: (raw['decade'] as num?)?.toInt(),
          ),
    ],
    history: [
      for (final raw in (json['history'] as List? ?? const []))
        if (raw is Map<String, dynamic>)
          DjEvalPlay(
            trackId: '${raw['id']}',
            atMs: (raw['at_ms'] as num?)?.toInt() ?? 0,
            skip: raw['skip'] == true,
            heardSeconds: (raw['heard_seconds'] as num?)?.toDouble() ?? 0,
            fractionHeard: (raw['fraction_heard'] as num?)?.toDouble() ?? 0,
          ),
    ],
    favorites: [
      for (final id in (json['favorites'] as List? ?? const [])) '$id',
    ],
    playlist: [for (final id in (json['playlist'] as List? ?? const [])) '$id'],
    dislikes: [for (final id in (json['dislikes'] as List? ?? const [])) '$id'],
    vetoedArtists: [
      for (final artist in (json['vetoed_artists'] as List? ?? const []))
        '$artist',
    ],
  );
}

class DjEvalMetrics {
  const DjEvalMetrics({
    required this.hitRateAt20,
    required this.vetoedArtistShare,
    required this.skippedArtistShare,
    required this.unrelatedShare,
    required this.diversity,
  });
  final double hitRateAt20;
  final double vetoedArtistShare;
  final double skippedArtistShare;
  final double unrelatedShare;
  final double diversity;

  @override
  String toString() =>
      'hit@20=${(hitRateAt20 * 100).toStringAsFixed(1)}% '
      'vetoed=${(vetoedArtistShare * 100).toStringAsFixed(1)}% '
      'skipped=${(skippedArtistShare * 100).toStringAsFixed(1)}% '
      'unrelated=${(unrelatedShare * 100).toStringAsFixed(1)}% '
      'diversity=${diversity.toStringAsFixed(3)}';
}

class DjEvalReport {
  const DjEvalReport({
    required this.hiddenCount,
    required this.poolSize,
    required this.v1,
    required this.v2,
  });
  final int hiddenCount;
  final int poolSize;
  final DjEvalMetrics v1;
  final DjEvalMetrics v2;

  @override
  String toString() =>
      'fixture tracks=$poolSize hidden=$hiddenCount\n'
      '  v1 $v1\n'
      '  v2 $v2';
}

const _limit = 20;
const _hiddenPlays = 20;
const _candidatePrior = 0.5;
const _coherenceThreshold = 0.5;
const _seed = 7;

String _primary(String artist) =>
    coherenceNorm(djArtists(artist).firstOrNull ?? artist);

/// Leave-last-N-out comparison of the v1 and v2 rankers.
DjEvalReport evaluateDjFixture(DjEvalFixture fixture) {
  final byId = {for (final entry in fixture.tracks) entry.track.id: entry};
  final completed = [
    for (final play in fixture.history)
      if (!play.skip) play,
  ]..sort((a, b) => b.atMs.compareTo(a.atMs));
  final hiddenCount = completed.length.clamp(0, _hiddenPlays);
  final hidden = {for (final play in completed.take(hiddenCount)) play.trackId};
  final visible = [
    for (final play in fixture.history)
      if (play.skip || !hidden.contains(play.trackId)) play,
  ];
  final seeds = [
    for (final play in completed.skip(hiddenCount)) ?byId[play.trackId],
  ].take(5).toList();
  final vetoed = {for (final artist in fixture.vetoedArtists) _primary(artist)};
  final skipped = {
    for (final play in fixture.history)
      if (play.skip)
        if (byId[play.trackId] case final entry?) _primary(entry.track.artist),
  };
  final unrelated = {
    if (seeds.isNotEmpty)
      for (final entry in fixture.tracks)
        if (_coherence(entry, seeds) < _coherenceThreshold) entry.track.id,
  };
  final recent = [
    for (final play in visible)
      if (!play.skip) play,
  ];
  final recentKeys = [for (final play in recent) play.trackId];
  final recentArtists = [
    for (final id in recentKeys)
      if (byId[id] case final entry?) entry.track.artist,
  ];

  final v1Ids = _runV1(
    fixture,
    byId,
    visible,
    hidden,
    seeds,
    recentKeys,
    recentArtists,
  );
  final v2Ids = _runV2(
    fixture,
    byId,
    visible,
    hidden,
    seeds,
    recentKeys,
    recentArtists,
  );

  DjEvalMetrics metrics(
    List<String> picks,
    List<List<double>> vectors,
    Set<String> vetoedSet,
    Set<String> skippedSet,
    Set<String> unrelatedSet,
  ) {
    final hits = picks.where(hidden.contains).length;
    final vetoedCount = picks.where((id) {
      final entry = byId[id];
      return entry != null && vetoedSet.contains(_primary(entry.track.artist));
    }).length;
    final skippedCount = picks.where((id) {
      final entry = byId[id];
      return entry != null && skippedSet.contains(_primary(entry.track.artist));
    }).length;
    final unrelatedCount = picks.where(unrelatedSet.contains).length;
    return DjEvalMetrics(
      hitRateAt20: hidden.isEmpty ? 0 : hits / hidden.length,
      vetoedArtistShare: picks.isEmpty ? 0 : vetoedCount / picks.length,
      skippedArtistShare: picks.isEmpty ? 0 : skippedCount / picks.length,
      unrelatedShare: picks.isEmpty ? 0 : unrelatedCount / picks.length,
      diversity: _diversity(vectors),
    );
  }

  final v1Vectors = [
    for (final id in v1Ids)
      if (byId[id] case final entry?) embedDjTrack(entry.track),
  ];
  final stats = DjTokenStatsCache().statsFor([
    for (final entry in fixture.tracks) entry.track,
  ]);
  final v2Vectors = [
    for (final id in v2Ids)
      if (byId[id] case final entry?)
        embedDjTrackV2(
          entry.track,
          stats,
          tagsOf: (artist) => _tagsOf(fixture, artist),
        ),
  ];
  return DjEvalReport(
    hiddenCount: hiddenCount,
    poolSize: fixture.tracks.length,
    v1: metrics(v1Ids, v1Vectors, vetoed, skipped, unrelated),
    v2: metrics(v2Ids, v2Vectors, vetoed, skipped, unrelated),
  );
}

List<String> _runV1(
  DjEvalFixture fixture,
  Map<String, DjEvalTrack> byId,
  List<DjEvalPlay> visible,
  Set<String> hidden,
  List<DjEvalTrack> seeds,
  List<String> recentKeys,
  List<String> recentArtists,
) {
  rust.DjTrack input(DjEvalTrack entry) => rust.DjTrack(
    artist: entry.track.artist,
    title: entry.track.title,
    album: entry.track.album,
    genres: entry.track.genres,
  );
  final events = <rust.DjEventInput>[
    for (final play in visible)
      if (byId[play.trackId] case final entry?)
        rust.DjEventInput(
          track: input(entry),
          skip: play.skip,
          atMs: play.atMs,
        ),
  ];
  final profile = rust.djBuildTasteProfile(
    favorites: [
      for (final id in fixture.favorites)
        if (byId[id] case final entry?) input(entry),
    ],
    playlistTracks: [
      for (final id in fixture.playlist)
        if (byId[id] case final entry?) input(entry),
    ],
    history: [
      for (final play in visible)
        if (!play.skip && !hidden.contains(play.trackId))
          if (byId[play.trackId] case final entry?) input(entry),
    ],
    events: events,
    nowMs: fixture.nowMs,
    halfLifeMinutes: 14 * 24 * 60,
  );
  final picks = rust.djRankCandidates(
    request: rust.DjRankRequest(
      candidates: [
        for (final entry in fixture.tracks)
          rust.DjRankCandidate(
            track: input(entry),
            prior: _candidatePrior,
            keys: [entry.track.id],
            adjust: 0,
            coherenceBonus: 0,
          ),
      ],
      profile: Float64List.fromList(profile.vector),
      limit: _limit,
      current: seeds.isEmpty ? null : input(seeds.first),
      blockedKeys: const [],
      recentKeys: recentKeys,
      skippedArtists: [
        for (final id
            in fixture.history.where((p) => p.skip).map((p) => p.trackId))
          if (byId[id] case final entry?) entry.track.artist,
      ],
      queueTailArtists: recentArtists,
      lambda: 0.7,
      artistCooldown: true,
      heardKeys: const [],
      heardShare: null,
    ),
  );
  return [for (final pick in picks) fixture.tracks[pick.index].track.id];
}

List<String> _runV2(
  DjEvalFixture fixture,
  Map<String, DjEvalTrack> byId,
  List<DjEvalPlay> visible,
  Set<String> hidden,
  List<DjEvalTrack> seeds,
  List<String> recentKeys,
  List<String> recentArtists,
) {
  final ranker = DjRankerV2(tagsOf: (artist) => _tagsOf(fixture, artist));
  final tracks = [for (final entry in fixture.tracks) entry.track];
  final stats = ranker.tokenStats(tracks);
  final known = {
    for (final entry in fixture.tracks) entry.track.id: entry.track,
  };
  final signals = DjTasteSignals(
    favorites: [
      for (final id in fixture.favorites)
        if (byId[id] case final entry?) entry.track,
    ],
    playlistTracks: [
      for (final id in fixture.playlist)
        if (byId[id] case final entry?) entry.track,
    ],
    history: [
      for (final play in visible)
        if (!play.skip && !hidden.contains(play.trackId))
          if (byId[play.trackId] case final entry?) entry.track,
    ],
    plays: [
      for (final play in visible)
        if (byId[play.trackId] case final entry?)
          DjEvent(
            play.skip ? DjSignal.skip : DjSignal.complete,
            play.trackId,
            DateTime.fromMillisecondsSinceEpoch(play.atMs),
            artist: entry.track.artist,
            heardSeconds: play.heardSeconds,
            fractionHeard: play.fractionHeard,
          ),
    ],
    disliked: [
      for (final id in fixture.dislikes)
        if (byId[id] case final entry?) entry.track,
    ],
    vetoedArtists: fixture.vetoedArtists,
  );
  final profile = ranker.profile(
    signals,
    stats,
    known: known,
    now: DateTime.fromMillisecondsSinceEpoch(fixture.nowMs),
  );
  final candidates = [
    for (final entry in fixture.tracks)
      DjV2Candidate(
        DjCandidate(entry.track, '', prior: _candidatePrior, library: true),
        CoherenceResult(_coherence(entry, seeds), ''),
      ),
  ];
  final result = ranker.rank(
    candidates: candidates,
    profile: profile,
    tokenStats: stats,
    limit: _limit,
    current: seeds.isEmpty ? null : seeds.first.track,
    recentKeys: recentKeys.toSet(),
    blockedKeys: const {},
    dislikedKeys: {
      for (final id in fixture.dislikes)
        if (byId[id] case final entry?) ...recommendationTrackKeys(entry.track),
    },
    recentArtists: recentArtists.toSet(),
    coherenceThreshold: seeds.isEmpty ? 0 : _coherenceThreshold,
    lambda: 0.7,
    seed: _seed,
    perArtistCap: 0,
    perGenreCap: 0,
    perDecadeCap: 0,
  );
  return [for (final pick in result.picks) pick.track.id];
}

List<String> _tagsOf(DjEvalFixture fixture, String artist) {
  final key = _primary(artist);
  return [
    for (final entry in fixture.tracks)
      if (_primary(entry.track.artist) == key) ...entry.tags,
  ];
}

double _coherence(DjEvalTrack candidate, List<DjEvalTrack> seeds) {
  final tags = {
    for (final tag in [...candidate.track.genres, ...candidate.tags])
      tag.trim().toLowerCase(),
  };
  if (tags.isEmpty) return 0;
  var best = 0.0;
  for (final seed in seeds) {
    final seedTags = {
      for (final tag in [...seed.track.genres, ...seed.tags])
        tag.trim().toLowerCase(),
    };
    if (seedTags.isEmpty) continue;
    final shared = tags.where(seedTags.contains).length;
    best = best > shared / tags.length ? best : shared / tags.length;
  }
  return best;
}

double _diversity(List<List<double>> vectors) {
  if (vectors.length < 2) return 0;
  var total = 0.0;
  var pairs = 0;
  for (var i = 0; i < vectors.length; i++) {
    for (var j = i + 1; j < vectors.length; j++) {
      total += djCosine(vectors[i], vectors[j]);
      pairs++;
    }
  }
  return 1 - total / pairs;
}
