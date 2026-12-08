import 'dart:math' as math;

import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/reco_memory.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/recs_coherence.dart';
import 'package:aurora_music/features/dj/application/recs_item.dart';
import 'package:aurora_music/features/dj/application/suggestions_models.dart';

/// Applies the repetition window and the artist-coherence gate over the
/// candidate pool. Each relaxation tier is filtered before the gate, so memory
/// relaxation brings back unheard candidates instead of recently heard ones.
({List<RecsItem> pool, Map<RecsItem, CoherenceResult> coherence})
memoryAndCoherenceGate({
  required SessionContext ctx,
  required List<RecsItem> items,
  required DateTime now,
  required TasteProfile combined,
  required RecsMemory memory,
  required SuggestionsDiagnostics diag,
  ArtistGraph? graph,
}) {
  // Artist coherence with the seed (never by title). Hard gate: unrelated
  // candidates (below djRelatedThreshold) enter only when related ones are short.
  final coh = seedCoherence(
    features: combined.features,
    favoriteArtists: ctx.favoriteArtists,
    listenedArtists: ctx.listenedArtists,
    current: ctx.current,
    graph: graph,
  );
  final cohOf = <RecsItem, CoherenceResult>{
    for (final i in items)
      i: scoreCoherence(
        i.track,
        coh,
        decade: i.decade,
        genres: graph?.tagsOf(i.artist) ?? const [],
      ),
  };

  // With a quota, tracks already in the library count as "already heard" and
  // cool down with a short window (djHeardCooldown) instead of 7 days.
  final share = ctx.heardShare ?? 0;
  final heardKeys = share > 0
      ? {for (final t in ctx.library) ...recommendationTrackKeys(t)}
      : const <String>{};
  bool heardOf(RecsItem i) =>
      recommendationTrackKeys(i.track).any(heardKeys.contains);
  Duration windowOf(RecsItem i) => heardOf(i) ? djHeardCooldown : memory.window;

  // Repetition-filter relaxation steps: full window, half, quarter and no
  // filter (then only the penalty weighs).
  List<RecsItem> eligible(double tier) => [
    for (final i in items)
      if (() {
        final age = memory.ageOf(i.track, now);
        if (age != null && age < windowOf(i) * tier) return false;
        return !(tier >= 0.5 &&
            recommendationTrackKeys(i.track).any(ctx.recentKeys.contains));
      }())
        i,
  ];
  // The coherence gate runs on the eligible pool of each tier: if it ran
  // first, it would cut to ~limit and memory relaxation would bring back
  // already heard tracks instead of other candidates.
  var pool = const <RecsItem>[];
  for (final tier in const [1.0, 0.5, 0.25, 0.0]) {
    pool = eligible(tier);
    diag.memoryTier = tier;
    diag.afterMemory = pool.length;
    if (!coh.isEmpty && pool.isNotEmpty) {
      final gate = coherenceGate(
        pool,
        result: (i) => cohOf[i]!,
        artist: (i) => i.artist,
        limit: ctx.limit,
        artistCap: math.max(1, (ctx.limit / 5).ceil()),
        lastResort: (i) => i.candidate.bucket == RecBucket.discovery,
      );
      diag.coherenceRelaxed = gate.relaxed;
      pool = gate.kept;
    }
    diag.afterCoherence = pool.length;
    if (pool.length >= ctx.limit) break;
  }
  return (pool: pool, coherence: cohOf);
}
