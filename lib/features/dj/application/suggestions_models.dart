import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';

/// Weight of artist coherence in the relevance score.
const djCoherenceWeight = 1.2;

class ParticipantTaste {
  const ParticipantTaste(this.id, this.profile, {this.weight = 1});
  final String id;
  final TasteProfile profile;
  final double weight;
}

class SessionContext {
  const SessionContext({
    required this.participants,
    this.mode = DjMode.discover,
    this.current,
    this.queueTail = const [],
    this.recentKeys = const {},
    this.skippedArtists = const {},
    this.favoriteArtists = const {},
    this.listenedArtists = const {},
    this.library = const [],
    this.extraCandidates = const [],
    this.filters = const DjFilters(),
    this.limit = 10,
    this.now,
    this.seed,
    this.remember = true,
    this.heardShare,
  });
  final List<ParticipantTaste> participants;
  final DjMode mode;
  final Track? current;
  final List<Track> queueTail;
  final Set<String> recentKeys, skippedArtists, favoriteArtists;

  /// Recently listened artists (they seed the coherence context).
  final Set<String> listenedArtists;
  final List<Track> library;
  final List<DjCandidate> extraCandidates;
  final DjFilters filters;
  final int limit;
  final DateTime? now;
  final int? seed;
  final bool remember;

  /// Share (0..1) of already-heard tracks per batch; `library` defines what
  /// counts as heard. null = no quota (Jam behavior).
  final double? heardShare;
}

class Suggestion {
  const Suggestion(
    this.track,
    this.reason,
    this.comment, {
    this.forParticipant,
    this.bucket = RecBucket.similar,
    this.coherence = 0.5,
    this.coherenceReason = '',
  });
  final Track track;

  /// Artist coherence with the seed/taste (0..1, 0.5 = no data).
  final double coherence;
  final String coherenceReason;

  /// Human-readable reason in Spanish («Porque escuchas X», «Descubrimiento»…).
  final String reason;

  /// Short transition phrase (local templates).
  final String comment;

  /// Participant this suggestion is for (round-robin turn in a Jam).
  final String? forParticipant;
  final RecBucket bucket;
}

/// Candidate source for one bucket. Must tolerate failures: if it throws or
/// takes longer than [SuggestionsApi.sourceTimeout] (or whatever remains of
/// [SuggestionsApi.budget]) it is ignored.
class RecSource {
  const RecSource(this.bucket, this.fetch);
  final RecBucket bucket;
  final Future<List<DjCandidate>> Function(SessionContext ctx, int want) fetch;
}

const defaultRecMix = <RecBucket, double>{
  RecBucket.similar: 0.50,
  RecBucket.adjacent: 0.30,
  RecBucket.discovery: 0.05, // deliberately off-profile: minimum quota
  RecBucket.lastfm: 0.08, // small quota: the local profile leads
  RecBucket.radio: 0.20, // caller's YouTube radio: penalized without a quota
};

/// How many candidates survive each stage of the last `getSuggestions`.
/// `ladder` records the relaxation steps used (empty = none needed).
class SuggestionsDiagnostics {
  int gathered = 0, afterFilters = 0, afterCoherence = 0, afterMemory = 0;
  int picked = 0;
  double memoryTier = 1; // 1 = full window, 0 = no memory filter
  bool coherenceRelaxed = false;
  Map<RecBucket, int> gatheredByBucket = {};
  Map<RecBucket, int> pickedByBucket = {};
  final ladder = <String>[];

  @override
  String toString() =>
      'recs gathered=$gathered(${gatheredByBucket.entries.map((e) => '${e.key.name}:${e.value}').join(',')}) '
      'filters=$afterFilters coherence=$afterCoherence'
      '${coherenceRelaxed ? '(relaxed)' : ''} memory=$afterMemory@$memoryTier '
      'picked=$picked ladder=$ladder';
}

/// A ranked suggestion before it becomes a [Suggestion] with its comment.
typedef RecsPick = ({
  Track track,
  String reason,
  String? forParticipant,
  RecBucket bucket,
  double coherence,
  String coherenceReason,
});
