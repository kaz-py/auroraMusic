import 'dart:async';
import 'dart:math' as math;

import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/suggestions_models.dart';

/// Gathers candidates from the configured buckets and fills gaps with the
/// library. Keeps the last non-empty list of each session context.
class RecsCandidatePool {
  RecsCandidatePool({
    this.fetchCandidates,
    this.sources = const [],
    this.mix = defaultRecMix,
    this.sourceTimeout = const Duration(seconds: 6),
  });

  /// Compatibility: a single source that counts as the `similar` bucket.
  final Future<List<DjCandidate>> Function(SessionContext ctx)? fetchCandidates;
  final List<RecSource> sources;
  final Map<RecBucket, double> mix;
  final Duration sourceTimeout;

  static const _cacheCapacity = 16;
  final _cache = <String, List<DjCandidate>>{};

  /// Session key: mode plus the sorted participant ids.
  static String contextKey(SessionContext c) =>
      '${c.mode.name}|${(c.participants.map((p) => p.id).toList()..sort()).join(',')}';

  Future<List<DjCandidate>> gather(
    SessionContext ctx, {
    int boost = 1,
    Duration? timeout,
  }) async {
    final want = math.max(ctx.limit, 10) * boost;
    Future<List<DjCandidate>> run(
      RecBucket bucket,
      Future<List<DjCandidate>> Function() call,
    ) async {
      try {
        final out = await call().timeout(timeout ?? sourceTimeout);
        return [
          for (final c in out)
            DjCandidate(c.track, c.reason, prior: c.prior, bucket: bucket),
        ];
      } catch (_) {
        return const []; // no network or source down: the others continue
      }
    }

    final lists = await Future.wait([
      for (final s in sources)
        run(
          s.bucket,
          () => s.fetch(
            ctx,
            math.max(4, ((mix[s.bucket] ?? 0.2) * want * 2).ceil()),
          ),
        ),
      if (fetchCandidates != null)
        run(RecBucket.similar, () => fetchCandidates!(ctx)),
    ]);
    return [...ctx.extraCandidates, for (final l in lists) ...l];
  }

  void remember(String key, List<DjCandidate> candidates) {
    if (candidates.isEmpty) return;
    if (_cache.length >= _cacheCapacity) _cache.remove(_cache.keys.first);
    _cache[key] = candidates;
  }

  List<DjCandidate> recall(String key) => _cache[key] ?? const [];

  /// Library as filler: `all` includes it whole (last resort); otherwise only
  /// with low supply or a heard quota (then a sample).
  List<DjCandidate> withLibrary(
    SessionContext ctx,
    List<DjCandidate> base,
    math.Random rnd, {
    bool all = false,
  }) {
    final heardOn = (ctx.heardShare ?? 0) > 0;
    // Top up from the library when the sources are short of two batches; its
    // prior stays below source priors so explicitly fetched candidates lead.
    final lowSupply = base.length < ctx.limit * 2;
    if (!all && !lowSupply && !heardOn) return base;
    final inKnown = {for (final c in base) c.track.id};
    var fromLibrary = [
      for (final t in ctx.library)
        if (!inKnown.contains(t.id)) t,
    ];
    if (!all && !lowSupply) {
      fromLibrary = (fromLibrary..shuffle(rnd))
          .take(math.max(30, ctx.limit * 3))
          .toList();
    }
    return [
      ...base,
      for (final t in fromLibrary)
        DjCandidate(
          t,
          'De tu biblioteca',
          prior: 0.05,
          bucket: ctx.favoriteArtists.contains(djPrimaryArtist(t))
              ? RecBucket.similar
              : RecBucket.adjacent,
          library: true,
        ),
    ];
  }
}
