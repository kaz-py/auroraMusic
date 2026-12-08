// Stable suggestions API for Aurora (consumed by JAM and the DJ).
//
//   final api = SuggestionsApi(sources: [...]);          // all optional
//   Future<List<Suggestion>> api.getSuggestions(SessionContext ctx)
//
// SessionContext:
//   participants   List<ParticipantTaste>  profiles (1 = personal, N = Jam);
//                                          the profile NEVER leaves the device
//   mode / current / queueTail / recentKeys / skippedArtists / favoriteArtists
//   listenedArtists  recently listened artists (coherence seed)
//   library        local candidates (filler and offline fallback)
//   extraCandidates  candidates already fetched by the caller (e.g. the
//                  current track's YouTube radio); they join the mix
//   seed           exploration seed (null = different on every session)
//   remember       false = preview that does not consume memory
//   filters, limit (large batches such as 30 are accepted), now
//
// Candidates: `sources` (per bucket: similar 50 %, adjacent 30 %, discovery 5 %,
// configurable in `mix`) + `fetchCandidates` (compat.) + `extraCandidates`.
// If everything fails the last list of the same session is used and then
// `library`; it never returns empty while something is left to offer.
//
// Coherence: artist neighborhood (ArtistGraph) and seed genres; unrelated
// candidates enter only when there is not enough related material.
// Ranking: relevance with the profile + novelty (persisted 300-track / 7-day
// anti-repetition memory) + diversity (MMR, cap per artist, genre and decade) +
// exploration (epsilon-greedy weighted sampling). If the pool runs dry the
// repetition window is relaxed step by step instead of returning empty.
import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/reco_memory.dart';
import 'package:aurora_music/features/dj/application/recs_candidates.dart';
import 'package:aurora_music/features/dj/application/recs_coherence.dart';
import 'package:aurora_music/features/dj/application/recs_ranking.dart';
import 'package:aurora_music/features/dj/application/recs_taste.dart';
import 'package:aurora_music/features/dj/application/suggestions_models.dart';

export 'package:aurora_music/features/dj/application/recs_coherence.dart'
    show djDecade, seedCoherence, seedGraphArtists;
export 'package:aurora_music/features/dj/application/recs_taste.dart'
    show combineTasteProfiles, tasteTop;
export 'package:aurora_music/features/dj/application/suggestions_models.dart';

class SuggestionsApi {
  SuggestionsApi({
    this.fetchCandidates,
    this.sources = const [],
    this.mix = defaultRecMix,
    RecsMemory? memory,
    this.exploration = 0.2,
    this.sourceTimeout = const Duration(seconds: 6),
    this.budget = const Duration(seconds: 9),
    math.Random? random,
    this.graph,
  }) : memory = memory ?? RecsMemory.shared,
       _random = random ?? math.Random();

  /// Artist neighborhood and genre tags (optional).
  final ArtistGraph? graph;

  /// Compatibility: a single source that counts as the `similar` bucket.
  final Future<List<DjCandidate>> Function(SessionContext ctx)? fetchCandidates;
  final List<RecSource> sources;
  final Map<RecBucket, double> mix;
  final RecsMemory memory;

  /// Probability ε of choosing by weighted sampling instead of the best one.
  final double exploration;
  final Duration sourceTimeout;

  /// Total time `getSuggestions` has to ask the sources: the ladder ("sources
  /// x3") uses only what is left and, if nothing is left, returns what was
  /// already gathered. Callers should wait a bit longer than this (ranking,
  /// memory).
  final Duration budget;
  final math.Random _random;

  late final _pool = RecsCandidatePool(
    fetchCandidates: fetchCandidates,
    sources: sources,
    mix: mix,
    sourceTimeout: sourceTimeout,
  );
  late final _ranker = RecsRanker(
    memory: memory,
    mix: mix,
    exploration: exploration,
    graph: graph,
  );

  /// Counters from the last `getSuggestions` (to debug "it runs out of recs").
  SuggestionsDiagnostics lastDiagnostics = SuggestionsDiagnostics();

  Future<List<Suggestion>> getSuggestions(SessionContext ctx) async {
    final key = RecsCandidatePool.contextKey(ctx);
    final now = ctx.now ?? DateTime.now();
    final rnd = math.Random(ctx.seed ?? _random.nextInt(1 << 30));
    final clock = Stopwatch()..start();
    await memory.ensureLoaded();
    final combined = combineTasteProfiles(ctx.participants);
    // Seed neighborhood, in parallel with the sources and within the total
    // budget; it has to be ready before ranking.
    final warming = graph?.warm(
      seedGraphArtists(
        features: combined.features,
        favoriteArtists: ctx.favoriteArtists,
        listenedArtists: ctx.listenedArtists,
        current: ctx.current,
      ),
      budget: _shorter(const Duration(seconds: 3), budget),
    );
    var candidates = await _pool.gather(
      ctx,
      timeout: _shorter(sourceTimeout, budget - clock.elapsed),
    );
    await warming;
    if (candidates.isNotEmpty) {
      _pool.remember(key, candidates);
    } else {
      candidates = _pool.recall(key);
    }

    // Ladder: memory and coherence already relax inside rank; if tracks are
    // still missing, the sources widen (x3) and then the whole library enters.
    final diag = SuggestionsDiagnostics();
    candidates = _pool.withLibrary(ctx, candidates, rnd);
    var picks = _ranker.rank(ctx, candidates, now, rnd, diag);
    final left = budget - clock.elapsed;
    if (picks.length < ctx.limit && left > Duration.zero) {
      diag.ladder.add('fuentes x3');
      // Without spare time, what was already ranked is not lost: keep it.
      final more = await _pool.gather(
        ctx,
        boost: 3,
        timeout: _shorter(sourceTimeout, left),
      );
      if (more.isNotEmpty) {
        _pool.remember(key, more);
        candidates = [...candidates, ...more];
        picks = _ranker.rank(ctx, candidates, now, rnd, diag);
      }
    }
    if (picks.length < ctx.limit) {
      diag.ladder.add('biblioteca completa');
      candidates = _pool.withLibrary(ctx, candidates, rnd, all: true);
      picks = _ranker.rank(ctx, candidates, now, rnd, diag);
    }
    lastDiagnostics = diag;
    assert(() {
      developer.log('$diag', name: 'aurora.recs');
      return true;
    }());
    if (ctx.remember) unawaited(memory.record(picks.map((p) => p.track), now));
    Track? prev = ctx.queueTail.isNotEmpty ? ctx.queueTail.last : ctx.current;
    return [
      for (var i = 0; i < picks.length; i++)
        () {
          final s = Suggestion(
            picks[i].track,
            picks[i].reason,
            djTransitionComment(
              prev,
              picks[i].track,
              ctx.mode,
              seed: i,
              now: now,
            ),
            forParticipant: picks[i].forParticipant,
            bucket: picks[i].bucket,
            coherence: picks[i].coherence,
            coherenceReason: picks[i].coherenceReason,
          );
          prev = picks[i].track;
          return s;
        }(),
    ];
  }

  static Duration _shorter(Duration a, Duration b) => a < b ? a : b;
}
