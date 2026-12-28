import 'dart:math' as math;

import 'package:aurora_music/bridge/api/dj.dart' as rust;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_embedding_v2.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/dj_types.dart';
import 'package:aurora_music/features/dj/application/reco_keys.dart';

/// Per-artist cap inside the v2 diversity window.
const djV2PerArtistCap = 2;
const djV2PerGenreCap = 3;
const djV2PerDecadeCap = 4;
const djV2CapWindow = 20;

/// Human-readable reason for a v2 pick code.
String djV2Reason(
  String code, {
  required DjCandidate candidate,
  Track? current,
  String? topArtist,
}) {
  if (candidate.reason.isNotEmpty) return candidate.reason;
  switch (code) {
    case 'continuity':
      return current == null
          ? 'Por tu escucha reciente'
          : 'Porque escuchaste ${current.title}';
    case 'coherence':
      return topArtist == null
          ? 'Artistas parecidos a tus gustos'
          : 'Artistas parecidos a $topArtist';
    case 'explore':
      return 'Descubrimiento';
    case 'prior':
    case 'taste':
      return switch (candidate.bucket) {
        RecBucket.radio => 'Radio de YouTube',
        RecBucket.fmtracker => 'Recomendado por FMTracker',
        RecBucket.discovery => 'Descubrimiento',
        RecBucket.adjacent =>
          topArtist == null
              ? 'Artistas parecidos a tus gustos'
              : 'Artistas parecidos a $topArtist',
        RecBucket.similar =>
          topArtist == null
              ? 'Más de lo que te gusta'
              : 'Porque escuchas $topArtist',
      };
    default:
      return candidate.reason.isEmpty ? 'De tu biblioteca' : candidate.reason;
  }
}

/// Candidate with its coherence with the seed, ready for the v2 ranker.
class DjV2Candidate {
  const DjV2Candidate(this.candidate, this.coherence);
  final DjCandidate candidate;
  final CoherenceResult coherence;
}

/// One v2 pick with the candidate it refers to.
class DjV2Pick {
  const DjV2Pick(this.item, this.score);
  final DjV2Candidate item;
  final rust.DjPickV2 score;

  Track get track => item.candidate.track;
}

/// Result of one v2 ranking pass.
class DjV2Result {
  const DjV2Result({required this.picks, required this.needsMore});
  final List<DjV2Pick> picks;
  final bool needsMore;

  bool get isEmpty => picks.isEmpty;
}

/// Single entry point to `djRankCandidatesV2`.
class DjRankerV2 {
  DjRankerV2({this.tagsOf});

  /// Optional tags (FMTracker / artist graph) merged into the v2 embedding.
  final DjTagsOf? tagsOf;

  final tokenCache = DjTokenStatsCache();

  rust.DjTokenStatsV2 tokenStats(List<Track> library) =>
      tokenCache.statsFor(library, tagsOf: tagsOf);

  /// Builds the v2 profile from raw signals with this ranker's tags.
  rust.DjTasteProfileV2 profile(
    DjTasteSignals signals,
    rust.DjTokenStatsV2 tokenStats, {
    required Map<String, Track> known,
    DateTime? now,
  }) => buildDjProfileV2(
    signals,
    tokenStats,
    known: known,
    tagsOf: tagsOf,
    now: now,
  );

  /// Builds the request and calls the Rust ranker.
  DjV2Result rank({
    required List<DjV2Candidate> candidates,
    required rust.DjTasteProfileV2 profile,
    required rust.DjTokenStatsV2 tokenStats,
    required int limit,
    Track? current,
    Set<String> recentKeys = const {},
    Set<String> blockedKeys = const {},
    Set<String> dislikedKeys = const {},
    Set<String> recentArtists = const {},
    double coherenceThreshold = djRelatedThreshold,
    double lambda = djMmrLambda,
    double exploration = 0,
    int? seed,
    int perArtistCap = djV2PerArtistCap,
    int perGenreCap = djV2PerGenreCap,
    int perDecadeCap = djV2PerDecadeCap,
    int capWindow = djV2CapWindow,
    double Function(Track track)? modeBias,
  }) {
    if (limit <= 0 || candidates.isEmpty) {
      return const DjV2Result(picks: [], needsMore: false);
    }
    final result = rust.djRankCandidatesV2(
      request: rust.DjRankRequestV2(
        candidates: [
          for (final item in candidates)
            rust.DjRankCandidateV2(
              track: djTrackInputV2(item.candidate.track, tagsOf: tagsOf),
              keys: recommendationTrackKeys(item.candidate.track).toList(),
              prior: item.candidate.prior,
              coherence: item.coherence.score,
              modeBias: modeBias?.call(item.candidate.track) ?? 0.0,
            ),
        ],
        profile: profile,
        tokenStats: tokenStats,
        limit: limit,
        current: current == null
            ? null
            : djTrackInputV2(current, tagsOf: tagsOf),
        recentKeys: recentKeys.toList(),
        blockedKeys: blockedKeys.toList(),
        dislikedKeys: dislikedKeys.toList(),
        recentArtists: recentArtists.toList(),
        coherenceThreshold: coherenceThreshold,
        lambda: lambda,
        exploration: exploration,
        seed: seed == null ? null : BigInt.from(seed),
        perArtistCap: math.max(0, perArtistCap),
        perGenreCap: math.max(0, perGenreCap),
        perDecadeCap: math.max(0, perDecadeCap),
        capWindow: math.max(1, capWindow),
      ),
    );
    return DjV2Result(
      picks: [
        for (final pick in result.picks) DjV2Pick(candidates[pick.index], pick),
      ],
      needsMore: result.needsMore,
    );
  }
}
