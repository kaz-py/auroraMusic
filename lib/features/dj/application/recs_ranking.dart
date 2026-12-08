import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/reco_memory.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/recs_gate.dart';
import 'package:aurora_music/features/dj/application/recs_item.dart';
import 'package:aurora_music/features/dj/application/recs_taste.dart';
import 'package:aurora_music/features/dj/application/suggestions_models.dart';

String _title(String s) => s
    .split(' ')
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// Ranks and selects the final suggestions: relevance, novelty, diversity
/// (MMR, caps per artist/genre/decade) and epsilon-greedy exploration.
class RecsRanker {
  const RecsRanker({
    required this.memory,
    required this.mix,
    required this.exploration,
    this.graph,
  });

  final RecsMemory memory;
  final Map<RecBucket, double> mix;
  final double exploration;
  final ArtistGraph? graph;

  List<RecsPick> rank(
    SessionContext ctx,
    List<DjCandidate> candidates,
    DateTime now,
    math.Random rnd,
    SuggestionsDiagnostics diag,
  ) {
    diag
      ..gathered = candidates.length
      ..gatheredByBucket = {}
      ..coherenceRelaxed = false
      ..memoryTier = 1;
    for (final c in candidates) {
      diag.gatheredByBucket.update(c.bucket, (n) => n + 1, ifAbsent: () => 1);
    }
    if (ctx.limit <= 0) return const [];
    final parts = [
      for (final p in ctx.participants)
        if (p.weight > 0 && !p.profile.isEmpty) p,
    ];
    final vecs = parts.isEmpty
        ? [Float32List(djVectorDims)]
        : [for (final p in parts) p.profile.vector];
    final combined = combineTasteProfiles(ctx.participants);
    final topArtist = tasteTop(combined, 'a:', 1).firstOrNull;
    final currentVector = ctx.current == null
        ? null
        : embedDjTrack(ctx.current!);

    // What is already queued or playing is never offered again.
    final inQueue = <String>{
      for (final t in [?ctx.current, ...ctx.queueTail])
        ...recommendationTrackKeys(t),
    };
    final inQueueNames = {
      for (final t in [?ctx.current, ...ctx.queueTail]) recsTrackKey(t),
    };
    final seen = <String>{...inQueue};
    final seenNames = <String>{...inQueueNames};
    final items = <RecsItem>[];
    final ordered = [...candidates]..sort((a, b) => b.prior.compareTo(a.prior));
    for (final c in ordered) {
      final t = c.track;
      final keys = recommendationTrackKeys(t);
      final name = recsTrackKey(t);
      if (keys.any(seen.contains) ||
          seenNames.contains(name) ||
          !ctx.filters.permits(t) ||
          t.isPendingSpotifyMatch ||
          !(t.isLocal || t.pageUrl != null)) {
        continue;
      }
      seen.addAll(keys);
      seenNames.add(name);
      items.add(RecsItem(c, embedDjTrack(t)));
    }

    diag.afterFilters = items.length;

    final gate = memoryAndCoherenceGate(
      ctx: ctx,
      items: items,
      now: now,
      combined: combined,
      memory: memory,
      diag: diag,
      graph: graph,
    );
    final pool = gate.pool;
    final cohOf = gate.coherence;

    // With a quota, tracks already in the library count as "already heard" and
    // cool down with a short window.
    final share = ctx.heardShare ?? 0;
    final heardKeys = share > 0
        ? {for (final t in ctx.library) ...recommendationTrackKeys(t)}
        : const <String>{};
    bool heardOf(RecsItem i) =>
        recommendationTrackKeys(i.track).any(heardKeys.contains);
    Duration windowOf(RecsItem i) =>
        heardOf(i) ? djHeardCooldown : memory.window;

    for (final i in pool) {
      final age = memory.ageOf(i.track, now);
      final novelty = age == null
          ? 0.0
          : 0.4 * math.exp(-age.inMinutes / windowOf(i).inMinutes);
      final bonus =
          djModeBonus(
            ctx.mode,
            i.track,
            now: now,
            knownArtists: ctx.favoriteArtists,
          ) -
          novelty -
          (recommendationTrackKeys(i.track).any(ctx.recentKeys.contains)
              ? djRecentPenalty
              : 0) -
          (ctx.skippedArtists.contains(i.artist) ? djSkippedArtistPenalty : 0) +
          djCoherenceWeight * (cohOf[i]!.score - 0.5) +
          djPriorWeight * i.candidate.prior +
          (currentVector == null
              ? 0
              : djContinuityWeight * djCosine(currentVector, i.vector));
      final cos = [for (final v in vecs) djCosine(v, i.vector)];
      i.rel = [for (final c in cos) djTasteWeight * c + bonus];
      i.mean = i.rel.reduce((a, b) => a + b) / i.rel.length;
      // Group affinity: at least two people like it.
      i.group = cos.where((c) => c > 0.15).length >= 2 ? 0.08 : 0;
    }

    final limit = ctx.limit;
    final artistCap = math.max(1, (limit / 5).ceil());
    final genreCap = math.max(2, (limit * 0.4).ceil());
    final decadeCap = math.max(2, (limit * 0.5).ceil());
    final artistsSoFar = [
      if (ctx.current != null && ctx.queueTail.isEmpty)
        djPrimaryArtist(ctx.current!),
      ...ctx.queueTail.map(djPrimaryArtist),
    ];
    final tailWindow = artistsSoFar.length > 9
        ? artistsSoFar.sublist(artistsSoFar.length - 9)
        : [...artistsSoFar];
    final chosen = <RecsItem>[];
    final turns = <String?>[];
    final byArtist = <String, int>{}, byGenre = <String, int>{};
    final byDecade = <int, int>{};
    final byBucket = <RecBucket, int>{};
    var heardPicked = 0;

    bool cooled(RecsItem i) =>
        i.artist.isEmpty ||
        ((artistsSoFar.isEmpty || artistsSoFar.last != i.artist) &&
            tailWindow.where((a) => a == i.artist).length < 2);
    bool capped(RecsItem i) =>
        (byArtist[i.artist] ?? 0) >= artistCap && i.artist.isNotEmpty ||
        (i.genre != null && (byGenre[i.genre] ?? 0) >= genreCap) ||
        (i.decade != null && (byDecade[i.decade] ?? 0) >= decadeCap);

    final remaining = [...pool];
    while (chosen.length < limit && remaining.isNotEmpty) {
      final turn = chosen.length % vecs.length;
      var options = [
        for (final i in remaining)
          if (cooled(i) && !capped(i)) i,
      ];
      if (options.isEmpty) {
        options = [
          for (final i in remaining)
            if (cooled(i)) i,
        ];
      }
      if (options.isEmpty) options = remaining; // never empty
      if (share > 0) {
        // Heard/new quota; if none of that class remains, any.
        final wantHeard = djWantHeard(heardPicked, chosen.length, share);
        final preferred = [
          for (final i in options)
            if (heardOf(i) == wantHeard) i,
        ];
        if (preferred.isNotEmpty) options = preferred;
      }
      final scores = <double>[];
      for (final i in options) {
        var redundancy = 0.0;
        for (final c in chosen) {
          redundancy = math.max(redundancy, djCosine(i.vector, c.vector));
        }
        final target = mix[i.candidate.bucket] ?? 0;
        final shareUsed = chosen.isEmpty
            ? 0.0
            : (byBucket[i.candidate.bucket] ?? 0) / chosen.length;
        final relevance = vecs.length > 1
            ? 0.6 * i.rel[turn] + 0.4 * i.mean + i.group
            : i.mean;
        scores.add(
          djMmrLambda * relevance -
              (1 - djMmrLambda) * redundancy +
              0.25 * (target - shareUsed) +
              0.03 * rnd.nextDouble(),
        );
      }
      var best = 0;
      if (options.length > 1 && rnd.nextDouble() < exploration) {
        // Weighted sampling (softmax): any of the good ones can come out.
        final top = scores.reduce(math.max);
        final w = [for (final s in scores) math.exp((s - top) / 0.12)];
        var r = rnd.nextDouble() * w.reduce((a, b) => a + b);
        for (var k = 0; k < w.length; k++) {
          r -= w[k];
          if (r <= 0) {
            best = k;
            break;
          }
        }
      } else {
        for (var k = 1; k < scores.length; k++) {
          if (scores[k] > scores[best]) best = k;
        }
      }
      final pick = options[best];
      if (share > 0 && heardOf(pick)) heardPicked++;
      remaining.remove(pick);
      chosen.add(pick);
      turns.add(parts.isEmpty ? null : parts[turn].id);
      artistsSoFar.add(pick.artist);
      tailWindow.add(pick.artist);
      if (tailWindow.length > 9) tailWindow.removeAt(0);
      byArtist.update(pick.artist, (n) => n + 1, ifAbsent: () => 1);
      if (pick.genre != null) {
        byGenre.update(pick.genre!, (n) => n + 1, ifAbsent: () => 1);
      }
      if (pick.decade != null) {
        byDecade.update(pick.decade!, (n) => n + 1, ifAbsent: () => 1);
      }
      byBucket.update(pick.candidate.bucket, (n) => n + 1, ifAbsent: () => 1);
    }

    String reasonOf(RecsItem i) {
      if (i.candidate.reason.isNotEmpty) return i.candidate.reason;
      return switch (i.candidate.bucket) {
        RecBucket.similar =>
          topArtist == null
              ? 'Más de lo que te gusta'
              : 'Porque escuchas ${_title(topArtist)}',
        RecBucket.adjacent =>
          topArtist == null
              ? 'Artistas parecidos a tus gustos'
              : 'Artistas parecidos a ${_title(topArtist)}',
        RecBucket.discovery => 'Descubrimiento',
        RecBucket.radio => 'Radio de YouTube',
        RecBucket.lastfm => 'Recomendado por Last.fm',
      };
    }

    diag
      ..picked = chosen.length
      ..pickedByBucket = byBucket;
    return [
      for (var k = 0; k < chosen.length; k++)
        (
          track: chosen[k].track,
          reason: reasonOf(chosen[k]),
          forParticipant: turns[k],
          bucket: chosen[k].candidate.bucket,
          coherence: cohOf[chosen[k]]!.score,
          coherenceReason: cohOf[chosen[k]]!.reason,
        ),
    ];
  }
}
