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
// Coherence: artist neighborhood (ArtistGraph) and seed genres. Ranking is
// ALWAYS done by the Rust ranker v2 (`djRankCandidatesV2`): hard filters,
// taste-first score, MMR diversity, caps per artist/genre/decade and bounded
// exploration. When v2 reports `needs_more` the ladder fetches more candidates
// (sources x3, then the whole library) and re-ranks; external candidates below
// the coherence gate are never used as filler.
import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:aurora_music/bridge/api/dj.dart' as rust;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_embedding_v2.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/dj_ranker_v2.dart';
import 'package:aurora_music/features/dj/application/reco_keys.dart';
import 'package:aurora_music/features/dj/application/reco_memory.dart';
import 'package:aurora_music/features/dj/application/recs_candidates.dart';
import 'package:aurora_music/features/dj/application/recs_coherence.dart';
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
    DjRankerV2? ranker,
  }) : memory = memory ?? RecsMemory.shared,
       _random = random ?? math.Random(),
       _ranker = ranker;

  /// Artist neighborhood and genre tags (optional).
  final ArtistGraph? graph;

  /// Compatibility: a single source that counts as the `similar` bucket.
  final Future<List<DjCandidate>> Function(SessionContext ctx)? fetchCandidates;
  final List<RecSource> sources;
  final Map<RecBucket, double> mix;
  final RecsMemory memory;

  /// Probability ε of weighted exploration; v2 clamps it to [0.05, 0.1].
  final double exploration;
  final Duration sourceTimeout;

  /// Total time `getSuggestions` has to ask the sources: the ladder ("sources
  /// x3") uses only what is left and, if nothing is left, returns what was
  /// already gathered. Callers should wait a bit longer (ranking, memory).
  final Duration budget;
  final math.Random _random;

  DjRankerV2? _ranker;

  DjRankerV2 get ranker => _ranker ??= DjRankerV2(tagsOf: graph?.tagsOf);

  late final _pool = RecsCandidatePool(
    fetchCandidates: fetchCandidates,
    sources: sources,
    mix: mix,
    sourceTimeout: sourceTimeout,
  );

  /// Counters from the last `getSuggestions` (to debug "it runs out of recs").
  SuggestionsDiagnostics lastDiagnostics = SuggestionsDiagnostics();

  Future<List<Suggestion>> getSuggestions(SessionContext ctx) async {
    final key = RecsCandidatePool.contextKey(ctx);
    final now = ctx.now ?? DateTime.now();
    final seed = ctx.seed ?? _random.nextInt(1 << 30);
    final clock = Stopwatch()..start();
    await memory.ensureLoaded();
    final combined = combineTasteProfiles(ctx.participants);
    final warming = graph?.warm(
      seedGraphArtists(
        features: combined.features,
        favoriteArtists: ctx.favoriteArtists,
        listenedArtists: ctx.listenedArtists,
        current: ctx.current,
      ),
      budget: _shorter(const Duration(seconds: 3), budget),
    );
    var raw = await _pool.gather(
      ctx,
      timeout: _shorter(sourceTimeout, budget - clock.elapsed),
    );
    await warming;
    if (raw.isNotEmpty) {
      _pool.remember(key, raw);
    } else {
      raw = _pool.recall(key);
    }
    raw = _pool.withLibrary(ctx, raw, math.Random(seed));

    final diag = SuggestionsDiagnostics();
    final stats = ranker.tokenStats(ctx.library);
    final known = {
      for (final track in ctx.library) track.id: track,
      for (final candidate in raw) candidate.track.id: candidate.track,
    };
    final coherence = seedCoherence(
      features: combined.features,
      favoriteArtists: ctx.favoriteArtists,
      listenedArtists: ctx.listenedArtists,
      current: ctx.current,
      graph: graph,
    );
    final profile = _combinedProfile(ctx, stats, known);
    final pool = _prepare(ctx, raw, coherence, diag);
    var result = _runMemoryTiers(
      ctx,
      pool,
      profile,
      stats,
      coherence,
      now,
      seed,
      diag,
    );

    // Ladder 1: widen the sources x3 while there is budget left.
    final left = budget - clock.elapsed;
    if (result.picks.length < ctx.limit && left > Duration.zero) {
      diag.ladder.add('fuentes x3');
      final more = await _pool.gather(
        ctx,
        boost: 3,
        timeout: _shorter(sourceTimeout, left),
      );
      if (more.isNotEmpty) {
        _pool.remember(key, more);
        raw = [...raw, ...more];
        final widened = _prepare(ctx, raw, coherence, diag);
        result = _runMemoryTiers(
          ctx,
          widened,
          profile,
          stats,
          coherence,
          now,
          seed,
          diag,
        );
      }
    }

    // Ladder 2: the whole library joins (external candidates still gated).
    if (result.picks.length < ctx.limit) {
      diag.ladder.add('biblioteca completa');
      raw = _pool.withLibrary(ctx, raw, math.Random(seed), all: true);
      final widened = _prepare(ctx, raw, coherence, diag);
      result = _runMemoryTiers(
        ctx,
        widened,
        profile,
        stats,
        coherence,
        now,
        seed,
        diag,
      );
    }

    final picks = result.picks;
    diag
      ..picked = picks.length
      ..pickedByBucket = {
        for (final pick in picks)
          pick.item.candidate.bucket: picks
              .where(
                (p) => p.item.candidate.bucket == pick.item.candidate.bucket,
              )
              .length,
      };
    lastDiagnostics = diag;
    assert(() {
      developer.log('$diag', name: 'aurora.recs');
      return true;
    }());
    if (ctx.remember) {
      unawaited(memory.record(picks.map((p) => p.track), now));
    }
    final topArtist = _titleCase(tasteTop(combined, 'a:', 1).firstOrNull ?? '');
    Track? prev = ctx.queueTail.isNotEmpty ? ctx.queueTail.last : ctx.current;
    final participants = [
      for (final participant in ctx.participants)
        if (participant.weight > 0) participant.id,
    ];
    return [
      for (var i = 0; i < picks.length; i++)
        () {
          final pick = picks[i];
          final track = pick.track;
          final suggestion = Suggestion(
            track,
            djV2Reason(
              pick.score.reason,
              candidate: pick.item.candidate,
              current: ctx.current,
              topArtist: topArtist.isEmpty ? null : topArtist,
            ),
            djTransitionComment(prev, track, ctx.mode, seed: i, now: now),
            forParticipant: participants.isEmpty
                ? null
                : participants[i % participants.length],
            bucket: pick.item.candidate.bucket,
            coherence: pick.item.coherence.score,
            coherenceReason: pick.item.coherence.reason,
          );
          prev = track;
          return suggestion;
        }(),
    ];
  }

  /// Builds the v2 profile: one per participant, then a weighted average.
  rust.DjTasteProfileV2 _combinedProfile(
    SessionContext ctx,
    rust.DjTokenStatsV2 stats,
    Map<String, Track> known,
  ) {
    final parts = <({rust.DjTasteProfileV2 profile, double weight})>[];
    for (final participant in ctx.participants) {
      final signals = participant.profile.signals;
      final profile = signals == null || signals.isEmpty
          ? emptyDjProfileV2()
          : ranker.profile(signals, stats, known: known);
      parts.add((profile: profile, weight: participant.weight));
    }
    if (parts.isEmpty) return emptyDjProfileV2();
    return combineDjProfilesV2(parts);
  }

  /// Filters, deduplicates and scores the candidate pool's coherence.
  List<DjV2Candidate> _prepare(
    SessionContext ctx,
    List<DjCandidate> candidates,
    CoherenceContext coherence,
    SuggestionsDiagnostics diag,
  ) {
    final inQueue = <String>{
      for (final track in [?ctx.current, ...ctx.queueTail])
        ...recommendationTrackKeys(track),
    };
    final inQueueNames = {
      for (final track in [?ctx.current, ...ctx.queueTail]) recsTrackKey(track),
    };
    final seen = <String>{...inQueue};
    final seenNames = <String>{...inQueueNames};
    final out = <DjV2Candidate>[];
    diag
      ..gathered = candidates.length
      ..gatheredByBucket = {};
    for (final candidate in candidates) {
      diag.gatheredByBucket.update(
        candidate.bucket,
        (n) => n + 1,
        ifAbsent: () => 1,
      );
      final track = candidate.track;
      final keys = recommendationTrackKeys(track);
      final name = recsTrackKey(track);
      if (keys.any(seen.contains) ||
          seenNames.contains(name) ||
          !ctx.filters.permits(track) ||
          ctx.dislikedKeys.any(keys.contains) ||
          track.isPendingSpotifyMatch ||
          !(track.isLocal || track.pageUrl != null)) {
        continue;
      }
      seen.addAll(keys);
      seenNames.add(name);
      out.add(
        DjV2Candidate(
          candidate,
          scoreCoherence(
            track,
            coherence,
            decade: djDecade(track),
            genres: graph?.tagsOf(track.artist) ?? const [],
          ),
        ),
      );
    }
    diag.afterFilters = out.length;
    return out;
  }

  DjV2Result _runMemoryTiers(
    SessionContext ctx,
    List<DjV2Candidate> pool,
    rust.DjTasteProfileV2 profile,
    rust.DjTokenStatsV2 stats,
    CoherenceContext coherence,
    DateTime now,
    int seed,
    SuggestionsDiagnostics diag,
  ) {
    final threshold = coherence.isEmpty ? 0.0 : djRelatedThreshold;
    final limit = ctx.limit;
    final hasTaste = ctx.participants.any(
      (participant) =>
          participant.weight > 0 &&
          participant.profile.signals != null &&
          !participant.profile.signals!.isEmpty,
    );
    // Scaled caps keep the per-artist diversity but leave genre/decade open:
    // the Rust defaults (2/3/4 per 20) are tuned for large, mixed libraries
    // and would make a two-genre library unfillable.
    final artistCap = math.max(2, (limit / 5).ceil());
    var best = const DjV2Result(picks: [], needsMore: true);
    var bestTier = 1.0;

    DjV2Result better(DjV2Result candidate, double tier) {
      if (candidate.picks.length > best.picks.length) {
        best = candidate;
        bestTier = tier;
      } else if (candidate.picks.length == best.picks.length &&
          tier > bestTier) {
        best = candidate;
        bestTier = tier;
      }
      return best;
    }

    DjV2Result rankTier(double tier) {
      final eligible = _memoryEligible(ctx, pool, tier, now);
      diag
        ..memoryTier = tier
        ..afterMemory = eligible.length
        ..afterCoherence = eligible
            .where(
              (item) => threshold == 0 || item.coherence.score >= threshold,
            )
            .length;
      final strict = _rank(
        ctx,
        eligible,
        profile,
        stats,
        threshold,
        tier,
        seed,
        perArtistCap: djV2PerArtistCap,
        perGenreCap: djV2PerGenreCap,
        perDecadeCap: djV2PerDecadeCap,
        capWindow: djV2CapWindow,
      );
      if (strict.picks.length >= limit) return strict;
      final scaled = _rank(
        ctx,
        eligible,
        profile,
        stats,
        threshold,
        tier,
        seed,
        perArtistCap: artistCap,
        perGenreCap: 0,
        perDecadeCap: 0,
        capWindow: limit,
      );
      return better(scaled, tier);
    }

    // Filler used only when related material is short: related candidates and
    // the library always enter; unrelated external candidates only when there
    // is no taste yet or they come from the current track's radio. Discovery
    // goes last. Hard rejects never enter here.
    DjV2Result rankFiller(double tier, {required bool penalizeDiscovery}) {
      final eligible = _memoryEligible(ctx, pool, tier, now);
      return _rank(
        ctx,
        [
          for (final item in eligible)
            if (!item.coherence.hardReject &&
                (item.coherence.score >= threshold ||
                    item.candidate.library ||
                    !hasTaste ||
                    item.candidate.bucket == RecBucket.radio))
              DjV2Candidate(
                DjCandidate(
                  item.candidate.track,
                  item.candidate.reason,
                  prior:
                      penalizeDiscovery &&
                          item.candidate.bucket == RecBucket.discovery
                      ? 0.001
                      : item.candidate.prior,
                  bucket: item.candidate.bucket,
                  library: item.candidate.library,
                ),
                item.coherence,
              ),
        ],
        profile,
        stats,
        0,
        tier,
        seed,
        perArtistCap: artistCap,
        perGenreCap: 0,
        perDecadeCap: 0,
        capWindow: limit,
      );
    }

    var result = rankTier(1.0);
    if (result.picks.length >= limit) return result;
    result = better(
      rankFiller(1.0, penalizeDiscovery: best.picks.isNotEmpty),
      1.0,
    );
    if (result.picks.length >= limit) return result;
    for (final tier in const [0.5, 0.25, 0.0]) {
      result = rankTier(tier);
      if (result.picks.length >= limit) return result;
      result = better(
        rankFiller(tier, penalizeDiscovery: best.picks.isNotEmpty),
        tier,
      );
      if (result.picks.length >= limit) return result;
    }
    diag.coherenceRelaxed = true;
    if (best.picks.isNotEmpty) return best;
    // Everything was a hard reject: rather than returning empty, let v2 rank
    // the doubtful pool (the last possible material).
    return _rank(
      ctx,
      pool,
      profile,
      stats,
      0,
      0,
      seed,
      perArtistCap: limit,
      perGenreCap: 0,
      perDecadeCap: 0,
      capWindow: limit,
    );
  }

  List<DjV2Candidate> _memoryEligible(
    SessionContext ctx,
    List<DjV2Candidate> pool,
    double tier,
    DateTime now,
  ) {
    if (tier <= 0) return pool;
    final heardKeys = (ctx.heardShare ?? 0) > 0
        ? {for (final track in ctx.library) ...recommendationTrackKeys(track)}
        : const <String>{};
    final out = <DjV2Candidate>[];
    for (final item in pool) {
      final track = item.candidate.track;
      final age = memory.ageOf(track, now);
      final heard = recommendationTrackKeys(track).any(heardKeys.contains);
      final window = heard ? djHeardCooldown : memory.window;
      if (age != null && age < window * tier) continue;
      out.add(item);
    }
    return out;
  }

  DjV2Result _rank(
    SessionContext ctx,
    List<DjV2Candidate> pool,
    rust.DjTasteProfileV2 profile,
    rust.DjTokenStatsV2 stats,
    double threshold,
    double tier,
    int seed, {
    required int perArtistCap,
    required int perGenreCap,
    required int perDecadeCap,
    required int capWindow,
  }) {
    if (pool.isEmpty) return const DjV2Result(picks: [], needsMore: false);
    final limit = ctx.limit;
    return ranker.rank(
      candidates: pool,
      profile: profile,
      tokenStats: stats,
      limit: limit,
      current: ctx.current,
      recentKeys: tier >= 0.5 ? ctx.recentKeys : const {},
      blockedKeys: {
        for (final track in [?ctx.current, ...ctx.queueTail])
          ...recommendationTrackKeys(track),
      },
      dislikedKeys: ctx.dislikedKeys,
      recentArtists: ctx.listenedArtists,
      coherenceThreshold: threshold,
      lambda: djMmrLambda,
      exploration: exploration,
      seed: seed,
      perArtistCap: perArtistCap,
      perGenreCap: perGenreCap,
      perDecadeCap: perDecadeCap,
      capWindow: capWindow,
      modeBias: (track) => djModeBonus(
        ctx.mode,
        track,
        now: ctx.now ?? DateTime.now(),
        knownArtists: ctx.favoriteArtists,
      ),
    );
  }

  static String _titleCase(String value) => value
      .split(' ')
      .map(
        (word) =>
            word.isEmpty ? word : word[0].toUpperCase() + word.substring(1),
      )
      .join(' ');

  static Duration _shorter(Duration a, Duration b) => a < b ? a : b;
}
