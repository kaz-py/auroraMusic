import 'dart:math';

import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_feedback.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/dj_ranker_v2.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/library/application/follow_boost.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/queue_engine.dart';
import 'package:aurora_music/app/session_store.dart';

/// Candidate gathering and ranker-v2 refill for the personal DJ. Kept apart
/// from [DjCoordinator] so both files stay small and the fallback ladder is
/// easy to follow.
class DjRefillPlanner {
  DjRefillPlanner({
    required this.ctx,
    required this.library,
    required this.engine,
    required this.store,
    required this.ranker,
  });

  final AppContext ctx;
  final LibraryStore library;
  final QueueEngine engine;
  final SessionStore store;
  final DjRankerV2 ranker;

  AppState get state => ctx.state;

  Future<void> perform(int generation) async {
    bool stale() =>
        generation != state.personalDjGeneration ||
        !state.personalDjActive ||
        state.disposed;
    if (stale() || engine.upcomingCount >= djUpcomingTarget) return;
    final discovery = state.personalDjIncludeDiscovery;
    final current = engine.currentTrack;
    final profile = engine.tasteProfile();
    final signals = profile.signals ?? DjTasteSignals.empty;
    final byId = {for (final track in state.tracks) track.id: track};
    final artistSignals = engine.djArtistSignals();
    final coherence = seedCoherence(
      features: profile.features,
      favoriteArtists: artistSignals.favorites,
      listenedArtists: artistSignals.listened,
      current: current,
      graph: ctx.artistGraph,
    );
    final candidates = <DjCandidate>[];
    void addLocal() {
      final local = recommendTracks(
        library: state.tracks,
        favoriteIds: state.favoriteIds,
        playlists: state.playlists,
        history: state.recentTracks,
        currentTrackId: current?.id,
        limit: 24,
        filters: state.djFilters,
        disliked: state.djFeedback.disliked,
        vetoedArtists: state.djFeedback.vetoedArtists,
        seedArtists: state.djSeedArtists,
        events: state.djEvents,
        ranker: ranker,
        graph: ctx.artistGraph,
      );
      for (var i = 0; i < local.length; i++) {
        candidates.add(
          DjCandidate(
            local[i].track,
            local[i].reason,
            prior: 0.6 / (1 + i / 5),
            library: true,
          ),
        );
      }
    }

    addLocal();

    // Vector store: nearest neighbours of the profile and the current track.
    try {
      await engine.embedDjTracks(state.tracks);
      if (stale()) return;
      await ctx.database.saveTasteProfile(profile.vector);
      final neighbours = [
        if (!profile.isEmpty)
          for (final n in await ctx.database.nearestTracks(
            profile.vector,
            k: 40,
          ))
            (track: n.track, continuity: false),
        if (current != null)
          for (final n in await ctx.database.nearestTracks(
            embedDjTrack(current),
            k: 20,
            exclude: {current.id},
          ))
            (track: n.track, continuity: true),
      ];
      if (stale()) return;
      for (var i = 0; i < neighbours.length; i++) {
        // Without discovery the DJ only uses tracks from the library.
        final track =
            byId[neighbours[i].track.id] ??
            (discovery ? neighbours[i].track : null);
        if (track == null) continue;
        candidates.add(
          DjCandidate(
            track,
            state.favoriteIds.contains(track.id)
                ? 'De tus favoritos'
                : neighbours[i].continuity
                ? 'Porque escuchaste ${current!.title}'
                : 'Parecido a tus favoritos',
            prior: 0.3 / (1 + i / 10),
            library: byId.containsKey(track.id),
          ),
        );
      }
    } catch (_) {
      if (stale()) return;
    }

    // Discovery: queries built from the taste profile, results embedded.
    if (discovery) {
      final top = tasteTop(profile, 'a:', 1).firstOrNull ?? '';
      final libraryArtists = {
        for (final t in state.tracks) coherenceNorm(djPrimaryArtist(t)),
      };
      final queries = djDiscoveryQueries(
        profile,
        used: state.djUsedQueries,
        fallback: current,
        neighbors: [
          for (final n in ctx.artistGraph.neighborsOf(top))
            if (!libraryArtists.contains(n)) n,
        ],
        skippedArtists: artistSignals.skipped,
      );
      for (final query in queries) {
        if (stale()) return;
        state.djUsedQueries.add(query.query);
        try {
          final results = await ctx.source.search(query.query, limit: 12);
          if (stale() || !state.personalDjIncludeDiscovery) return;
          await engine.embedDjTracks(results);
          if (stale()) return;
          for (var i = 0; i < results.length; i++) {
            candidates.add(
              DjCandidate(results[i], query.reason, prior: 0.5 / (1 + i / 5)),
            );
          }
        } catch (exception) {
          if (stale()) return;
          state.personalDjError = exception.toString();
          ctx.notify();
        }
      }
    }
    if (stale()) return;

    // Same engine (Spotify, YouTube radio and coherence filter) as autoplay.
    Future<void> addEngineSuggestions() async {
      final picks = await engine.engineSuggestions(limit: 24);
      if (stale()) return;
      for (var i = 0; i < picks.length; i++) {
        candidates.add(
          DjCandidate(
            picks[i].track,
            picks[i].reason,
            prior: 0.5 / (1 + i / 5),
            bucket: picks[i].bucket,
          ),
        );
      }
    }

    if (stale() || engine.upcomingCount >= djUpcomingTarget) return;
    await addEngineSuggestions();
    if (stale()) return;

    // Recompute after the awaits: the user may have queued tracks meanwhile.
    final limit = djUpcomingTarget - engine.upcomingCount;
    if (limit <= 0) return;
    state.personalDjSeenKeys.addAll(
      state.queue.expand(recommendationTrackKeys),
    );
    final stats = ranker.tokenStats(state.tracks);
    final v2Profile = ranker.profile(signals, stats, known: byId);
    final threshold = coherence.isEmpty ? 0.0 : djRelatedThreshold;
    final recentKeys = {
      for (final track in state.recentTracks.take(20))
        ...recommendationTrackKeys(track),
    };
    final recentArtists = {
      ...artistSignals.skipped,
      for (final track in state.recentTracks.take(10)) djPrimaryArtist(track),
    }..remove('');

    final tail = state.queue.reversed.take(2).map(djPrimaryArtist).toSet()
      ..remove('');
    final scored = _scoredCandidates(candidates, coherence);
    final preferred = <DjV2Pick>[];
    final blocked = {...state.personalDjSeenKeys};
    final disliked = state.djFeedback.dislikedKeys;
    DjV2Result rank({
      required double threshold,
      required int perArtistCap,
      required int perGenreCap,
      required int perDecadeCap,
      required int capWindow,
      bool avoidTail = false,
    }) {
      final pool = avoidTail
          ? [
              for (final item in scored)
                if (!tail.contains(djPrimaryArtist(item.candidate.track))) item,
            ]
          : scored;
      return ranker.rank(
        candidates: pool,
        profile: v2Profile,
        tokenStats: stats,
        limit: limit - preferred.length,
        current: current,
        recentKeys: recentKeys,
        blockedKeys: blocked,
        dislikedKeys: disliked,
        recentArtists: recentArtists,
        coherenceThreshold: threshold,
        lambda: 1 - state.djDiversity,
        exploration: 0.05,
        seed: state.random.nextInt(1 << 30),
        perArtistCap: perArtistCap,
        perGenreCap: perGenreCap,
        perDecadeCap: perDecadeCap,
        capWindow: capWindow,
        modeBias: (track) =>
            djModeBonus(
              state.djMode,
              track,
              now: DateTime.now(),
              knownArtists: {
                for (final r in state.recentTracks.take(30)) djPrimaryArtist(r),
              },
            ) +
            followedArtistBonus(track, state.followedArtistKeys()),
      );
    }

    final artistCap = max(2, (limit / 5).ceil());
    var result = rank(
      threshold: threshold,
      perArtistCap: djV2PerArtistCap,
      perGenreCap: djV2PerGenreCap,
      perDecadeCap: djV2PerDecadeCap,
      capWindow: djV2CapWindow,
      avoidTail: tail.isNotEmpty,
    );
    if (tail.isNotEmpty && result.picks.length < limit) {
      preferred.addAll(result.picks);
      for (final pick in preferred) {
        blocked.addAll(recommendationTrackKeys(pick.track));
      }
      result = rank(
        threshold: threshold,
        perArtistCap: djV2PerArtistCap,
        perGenreCap: djV2PerGenreCap,
        perDecadeCap: djV2PerDecadeCap,
        capWindow: djV2CapWindow,
      );
    }
    if (preferred.length + result.picks.length < limit) {
      // Keep the per-artist cap but open genre/decade: small or single-genre
      // libraries can still fill the queue without unrelated external tracks.
      result = rank(
        threshold: threshold,
        perArtistCap: artistCap,
        perGenreCap: 0,
        perDecadeCap: 0,
        capWindow: limit,
      );
    }
    if (preferred.length + result.picks.length < limit) {
      final known = scored
          .expand((e) => recommendationTrackKeys(e.candidate.track))
          .toSet();
      scored.addAll(
        _scoredCandidates([
          for (final track in state.tracks)
            if (!recommendationTrackKeys(track).any(known.contains))
              DjCandidate(track, 'De tu biblioteca', prior: 0.1, library: true),
        ], coherence),
      );
      result = rank(
        threshold: 0,
        perArtistCap: limit,
        perGenreCap: 0,
        perDecadeCap: 0,
        capWindow: limit,
      );
    }
    for (final pick in preferred.followedBy(result.picks)) {
      final reason = djV2Reason(
        pick.score.reason,
        candidate: pick.item.candidate,
        current: current,
        topArtist: tasteTop(profile, 'a:', 1).firstOrNull,
      );
      state.queue.add(pick.track);
      state.personalDjSeenKeys.addAll(recommendationTrackKeys(pick.track));
      state.personalDjReasons[pick.track.id] = reason;
    }
    if (preferred.isNotEmpty || result.picks.isNotEmpty) {
      await store.saveQueue();
      ctx.notify();
    }
  }

  List<DjV2Candidate> _scoredCandidates(
    List<DjCandidate> candidates,
    CoherenceContext coherence,
  ) {
    final seen = <String>{};
    final out = <DjV2Candidate>[];
    for (final candidate in candidates) {
      final track = candidate.track;
      final keys = recommendationTrackKeys(track);
      if (!library.isNativePlayable(track) ||
          !state.djFilters.permits(track) ||
          !permitsRecommendation(track, state.djFeedback)) {
        continue;
      }
      if (keys.any(seen.contains)) continue;
      seen.addAll(keys);
      out.add(
        DjV2Candidate(
          candidate,
          scoreCoherence(
            track,
            coherence,
            decade: djDecade(track),
            genres: ctx.artistGraph.tagsOf(track.artist),
          ),
        ),
      );
    }
    return out;
  }
}
