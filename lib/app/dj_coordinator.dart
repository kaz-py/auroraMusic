import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/library/application/follow_boost.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/queue_engine.dart';
import 'package:aurora_music/app/session_store.dart';

/// Recommendations, discovery and the personal DJ.
class DjCoordinator {
  DjCoordinator(
    this.ctx,
    this.library,
    this.engine,
    this.store, {
    required this.playCurrent,
  });

  final AppContext ctx;
  final LibraryStore library;
  final QueueEngine engine;
  final SessionStore store;
  final Future<void> Function() playCurrent;

  AppState get state => ctx.state;

  List<TrackRecommendation> get recommendations => recommendTracks(
    library: state.tracks,
    favoriteIds: state.favoriteIds,
    playlists: state.playlists,
    history: state.recentTracks,
    currentTrackId: engine.currentTrack?.id,
    filters: state.djFilters,
  );

  bool get canDiscoverRecommendations =>
      (strongestTasteArtist(
            library: state.tracks,
            favoriteIds: state.favoriteIds,
            playlists: state.playlists,
            history: state.recentTracks,
          ) !=
          null ||
      recommendations.isNotEmpty);

  bool get personalDjActive => state.personalDjActive;
  bool get personalDjIncludeDiscovery => state.personalDjIncludeDiscovery;

  bool get canStartPersonalDj {
    final queuedKeys = state.queue.expand(recommendationTrackKeys).toSet();
    final hasUnqueuedRecommendation = [
      ...recommendations.map((item) => item.track),
      if (state.personalDjIncludeDiscovery) ...state.discoveredRecommendations,
    ].any((track) => !recommendationTrackKeys(track).any(queuedKeys.contains));
    return hasUnqueuedRecommendation || hasPlayableUpcomingQueue;
  }

  bool get hasPlayableUpcomingQueue {
    if (engine.currentTrack == null ||
        !(state.playIntent ||
            state.busy ||
            ctx.audio.isPlaying ||
            state.loadedTrackId != null)) {
      return false;
    }
    if (state.shuffle) {
      return state.queue.asMap().entries.any(
        (entry) =>
            entry.key != state.queueIndex &&
            (state.repeat == RepeatMode.all ||
                !state.shufflePlayed.contains(entry.key)) &&
            library.isNativePlayable(entry.value),
      );
    }
    if (state.queueIndex + 1 < state.queue.length) {
      return state.queue
          .skip(state.queueIndex + 1)
          .any(library.isNativePlayable);
    }
    return state.repeat == RepeatMode.all &&
        state.queue.asMap().entries.any(
          (entry) =>
              entry.key != state.queueIndex &&
              library.isNativePlayable(entry.value),
        );
  }

  String recommendationTasteKey() {
    final sortedFavorites = state.favoriteIds.toList()..sort();
    return [
      jsonEncode(state.djFilters.toJson()),
      ...sortedFavorites,
      ...state.playlists.map(
        (playlist) => '${playlist.id}:${playlist.trackIds.join(',')}',
      ),
      ...state.recentTracks.map((track) => track.id),
    ].join('|');
  }

  DjMode get djMode => state.djMode;

  double get djDiversity => state.djDiversity;
  bool get djArtistCooldown => state.djArtistCooldown;

  Future<void> setDjDiversity(double value) async {
    value = value.clamp(0.0, djMaxDiversity);
    if (value == state.djDiversity) return;
    state.djDiversity = value;
    ++state.personalDjGeneration;
    ctx.notify();
    await ctx.preferences.setDouble('djDiversity', value);
  }

  Future<void> setDjArtistCooldown(bool value) async {
    if (value == state.djArtistCooldown) return;
    state.djArtistCooldown = value;
    ++state.personalDjGeneration;
    ctx.notify();
    await ctx.preferences.setBool('djArtistCooldown', value);
  }

  /// 0-1 affinity of [track] with the local profile (null if no taste yet).
  double? djTrackAffinity(Track track) => djAffinity(
    profile: engine.tasteProfile().vector,
    track: track,
    current: engine.currentTrack,
  );

  Future<void> setDjMode(DjMode mode) async {
    if (mode == state.djMode) return;
    state.djMode = mode;
    ++state.personalDjGeneration;
    ctx.notify();
    await ctx.preferences.setString('djMode', mode.name);
    if (state.personalDjActive && state.playIntent) {
      unawaited(refillPersonalDjQueue());
    }
  }

  /// Reorders Jam candidates with ONLY this device's profile (a single
  /// participant); the profile never leaves the machine.
  Future<List<Track>> rankForJam(List<Track> candidates, Track? current) async {
    final api = SuggestionsApi(
      fetchCandidates: (_) async => [
        for (var i = 0; i < candidates.length; i++)
          DjCandidate(candidates[i], '', prior: 0.5 / (1 + i / 5)),
      ],
    );
    final picks = await api.getSuggestions(
      SessionContext(
        participants: [ParticipantTaste('self', engine.tasteProfile())],
        mode: state.djMode,
        current: current,
        recentKeys: state.recentTracks
            .take(20)
            .expand(recommendationTrackKeys)
            .toSet(),
        limit: candidates.length,
      ),
    );
    return [for (final s in picks) s.track];
  }

  Future<void> setDjFilters(DjFilters filters) async {
    // Copy lists so external mutations cannot bypass invalidation.
    state.djFilters = DjFilters.fromJson(filters.toJson());
    ++state.recommendationDiscoveryGeneration;
    ++state.personalDjGeneration;
    state.discoveringRecommendations = false;
    state.discoveredRecommendations = [];
    state.recommendationDiscoveryError = null;
    state.personalDjError = null;
    ctx.notify();
    await ctx.preferences.setString('djFilters', jsonEncode(filters.toJson()));
    if (state.personalDjActive && state.playIntent) {
      unawaited(refillPersonalDjQueue());
    }
  }

  Future<void> refreshRecommendations() async {
    ++state.recommendationDiscoveryGeneration;
    state.discoveringRecommendations = false;
    state.discoveredRecommendations = [];
    state.recommendationDiscoveryError = null;
    ctx.notify();
    if (canDiscoverRecommendations) await discoverRecommendations();
  }

  Future<void> discoverRecommendations() async {
    if (state.discoveringRecommendations || state.disposed) return;
    final seed =
        strongestTasteArtist(
          library: state.tracks,
          favoriteIds: state.favoriteIds,
          playlists: state.playlists,
          history: state.recentTracks,
        ) ??
        recommendations.firstOrNull?.track.artist;
    if (seed == null) return;
    final generation = ++state.recommendationDiscoveryGeneration;
    final tasteKey = recommendationTasteKey();
    state.discoveringRecommendations = true;
    state.recommendationDiscoveryError = null;
    ctx.notify();
    try {
      final results = await ctx.source.search('$seed songs', limit: 12);
      if (generation != state.recommendationDiscoveryGeneration ||
          state.disposed ||
          tasteKey != recommendationTasteKey()) {
        return;
      }
      final seenIds = {...state.tracks.expand(recommendationTrackKeys)};
      final fresh = <Track>[];
      for (final track in results) {
        final keys = recommendationTrackKeys(track);
        if (!state.djFilters.permits(track) ||
            keys.any(seenIds.contains) ||
            track.isPendingSpotifyMatch ||
            track.pageUrl == null) {
          continue;
        }
        seenIds.addAll(keys);
        fresh.add(track);
      }
      state.discoveredRecommendations = fresh.take(6).toList();
      unawaited(engine.embedDjTracks(results));
    } catch (exception) {
      if (generation == state.recommendationDiscoveryGeneration &&
          !state.disposed &&
          tasteKey == recommendationTasteKey()) {
        state.recommendationDiscoveryError = exception.toString();
      }
    } finally {
      if (generation == state.recommendationDiscoveryGeneration &&
          !state.disposed) {
        state.discoveringRecommendations = false;
        ctx.notify();
      }
    }
  }

  void cancelRecommendationDiscovery() {
    if (!state.discoveringRecommendations) return;
    ++state.recommendationDiscoveryGeneration;
    state.discoveringRecommendations = false;
    ctx.notify();
  }

  /// "Start DJ": sets the mode and starts with local tracks (or the current
  /// track); if there is no local seed, asks the engine for a batch (YouTube or
  /// Spotify radio). false = could not start (Jam active, no music or network).
  /// Continuous refill is the one from [startPersonalDj]; nothing is
  /// reimplemented here.
  Future<bool> startDjSession({
    DjMode? mode,
    bool includeDiscovery = false,
  }) async {
    if (state.jamPlaybackActive) return false;
    if (mode != null) await setDjMode(mode);
    if (state.personalDjActive) return true;
    await startPersonalDj(includeDiscovery: includeDiscovery);
    if (!state.personalDjActive && !state.disposed) {
      final picks = await engine.engineSuggestions(limit: 12);
      await startPersonalDj(
        includeDiscovery: includeDiscovery,
        seeds: [for (final pick in picks) pick.track],
      );
    }
    return state.personalDjActive;
  }

  Future<void> startPersonalDj({
    bool includeDiscovery = false,
    List<Track> seeds = const [],
  }) async {
    if (state.jamPlaybackActive) return;
    if (state.personalDjActive) return;
    final preserveCurrent =
        engine.currentTrack != null &&
        (state.playIntent ||
            state.busy ||
            ctx.audio.isPlaying ||
            state.loadedTrackId != null);
    final existingKeys = preserveCurrent
        ? state.queue.expand(recommendationTrackKeys).toSet()
        : <String>{};
    final seedTracks = <Track>[];
    final seenKeys = <String>{...existingKeys};
    for (final track in [
      ...recommendations.map((item) => item.track),
      if (includeDiscovery) ...state.discoveredRecommendations,
      ...seeds,
    ]) {
      if (preserveCurrent && state.queue.length + seedTracks.length >= 24) {
        break;
      }
      final keys = recommendationTrackKeys(track);
      if (!library.isNativePlayable(track) ||
          !state.djFilters.permits(track) ||
          keys.any(seenKeys.contains)) {
        continue;
      }
      seenKeys.addAll(keys);
      seedTracks.add(track);
      if (seedTracks.length == 6) break;
    }
    if (seedTracks.isEmpty && !(preserveCurrent && hasPlayableUpcomingQueue)) {
      return;
    }
    ++state.personalDjGeneration;
    state.personalDjActive = true;
    state.personalDjIncludeDiscovery = includeDiscovery;
    state.djUsedQueries.clear();
    state.personalDjError = null;
    state.personalDjSeenKeys = seenKeys;
    ctx.notify();
    if (preserveCurrent) {
      final insertAt = state.queueIndex + 1;
      for (var i = 0; i < state.shuffleHistory.length; i++) {
        if (state.shuffleHistory[i] >= insertAt) {
          state.shuffleHistory[i] += seedTracks.length;
        }
      }
      final shiftedPlayed = state.shufflePlayed
          .map((index) => index >= insertAt ? index + seedTracks.length : index)
          .toSet();
      state.shufflePlayed
        ..clear()
        ..addAll(shiftedPlayed);
      state.queue.insertAll(insertAt, seedTracks);
      await store.saveQueue();
      ctx.notify();
      if (ctx.audio.isPlaying) {
        unawaited(refillPersonalDjQueue(force: true));
      }
      return;
    }
    state.queue = seedTracks;
    state.queueIndex = 0;
    state.shuffleHistory.clear();
    state.shufflePlayed
      ..clear()
      ..add(state.queueIndex);
    state.resumePosition = Duration.zero;
    state.playIntent = true;
    await playCurrent();
    if (state.personalDjActive && ctx.audio.isPlaying) {
      unawaited(refillPersonalDjQueue(force: true));
    }
  }

  void stopPersonalDj() {
    if (!state.personalDjActive) return;
    ++state.personalDjGeneration;
    state.personalDjActive = false;
    state.personalDjError = null;
    ctx.notify();
  }

  void setPersonalDjIncludeDiscovery(bool value) {
    if (state.personalDjIncludeDiscovery == value) return;
    state.personalDjIncludeDiscovery = value;
    ctx.notify();
  }

  /// Keeps about [djUpcomingTarget] DJ tracks ahead; refills below
  /// [djRefillThreshold] unless [force]d. Only appends after user choices.
  Future<void> refillPersonalDjQueue({bool force = false}) async {
    if (!state.personalDjActive || !state.playIntent || state.disposed) return;
    final pending = state.personalDjRefillTask;
    if (pending != null) {
      await pending;
      if (state.personalDjActive && state.playIntent && !state.disposed) {
        await refillPersonalDjQueue(force: force);
      }
      return;
    }
    if (state.queue.isEmpty || state.queueIndex < 0) return;
    if (djRefillCount(engine.upcomingCount, force: force) == 0) return;
    final generation = state.personalDjGeneration;
    final task = performPersonalDjRefill(generation).catchError((
      Object exception,
    ) {
      // A failure never turns the DJ off: a discreet notice and the safety net
      // keeps going.
      if (state.disposed) return;
      state.personalDjError = ctx.plain(exception);
      ctx.notify();
    });
    state.personalDjRefillTask = task;
    try {
      await task;
    } finally {
      if (identical(state.personalDjRefillTask, task)) {
        state.personalDjRefillTask = null;
      }
    }
  }

  Future<void> performPersonalDjRefill(int generation) async {
    bool stale() =>
        generation != state.personalDjGeneration ||
        !state.personalDjActive ||
        state.disposed;
    final discovery = state.personalDjIncludeDiscovery;
    final current = engine.currentTrack;
    final profile = engine.tasteProfile();
    final byId = {for (final track in state.tracks) track.id: track};
    final candidates = <DjCandidate>[];
    final local = recommendTracks(
      library: state.tracks,
      favoriteIds: state.favoriteIds,
      playlists: state.playlists,
      history: state.recentTracks,
      currentTrackId: current?.id,
      limit: 24,
      filters: state.djFilters,
    );
    for (var i = 0; i < local.length; i++) {
      candidates.add(
        DjCandidate(local[i].track, local[i].reason, prior: 0.6 / (1 + i / 5)),
      );
    }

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
          ),
        );
      }
    } catch (_) {
      if (stale()) return;
    }

    // Discovery: queries built from the taste profile, results embedded.
    if (discovery) {
      final signals = engine.djArtistSignals();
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
        skippedArtists: signals.skipped,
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
    final engineSuggestions = await engine.engineSuggestions();
    if (stale()) return;
    for (var i = 0; i < engineSuggestions.length; i++) {
      candidates.add(
        DjCandidate(
          engineSuggestions[i].track,
          engineSuggestions[i].reason,
          prior: 0.5 / (1 + i / 5),
          bucket: engineSuggestions[i].bucket,
        ),
      );
    }

    // Recompute after the awaits: the user may have queued tracks meanwhile.
    final limit = djUpcomingTarget - engine.upcomingCount;
    if (limit <= 0) return;
    state.personalDjSeenKeys.addAll(
      state.queue.expand(recommendationTrackKeys),
    );
    final signals = engine.djArtistSignals();
    final picks = rankDjCandidates(
      candidates: [
        for (final candidate in candidates)
          if (library.isNativePlayable(candidate.track)) candidate,
      ],
      profile: profile.vector,
      limit: limit,
      current: current,
      blockedKeys: state.personalDjSeenKeys,
      recentKeys: state.recentTracks
          .take(20)
          .expand(recommendationTrackKeys)
          .toSet(),
      skippedArtists: signals.skipped,
      queueTail: state.queue.skip(max(0, state.queueIndex)).toList(),
      filters: state.djFilters,
      lambda: 1 - state.djDiversity,
      artistCooldown: state.djArtistCooldown,
      heardKeys: {for (final t in state.tracks) ...recommendationTrackKeys(t)},
      heardShare: djHeardShare(state.djMode),
      coherence: seedCoherence(
        features: profile.features,
        favoriteArtists: signals.favorites,
        listenedArtists: signals.listened,
        current: current,
        graph: ctx.artistGraph,
      ),
      graph: ctx.artistGraph,
      adjust: (t) =>
          djModeBonus(
            state.djMode,
            t,
            now: DateTime.now(),
            knownArtists: {
              for (final r in state.recentTracks.take(30)) djPrimaryArtist(r),
            },
          ) +
          followedArtistBonus(t, state.followedArtistKeys()),
    );
    for (final pick in picks) {
      state.queue.add(pick.track);
      state.personalDjSeenKeys.addAll(recommendationTrackKeys(pick.track));
      state.personalDjReasons[pick.track.id] = pick.reason;
    }
    if (picks.isNotEmpty) {
      await store.saveQueue();
      ctx.notify();
    }
  }

  /// Reason of the next DJ-picked track, for the DJ panel.
  String? get personalDjNextReason {
    if (!state.personalDjActive || state.shuffle) return null;
    for (final track in state.queue.skip(state.queueIndex + 1)) {
      final reason = state.personalDjReasons[track.id];
      if (reason != null) return '${track.title} · $reason';
    }
    return null;
  }
}
