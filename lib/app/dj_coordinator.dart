import 'dart:async';
import 'dart:convert';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_feedback.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/dj_ranker_v2.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/dj_refill.dart';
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
  }) {
    _loadPreferences();
  }

  final AppContext ctx;
  final LibraryStore library;
  final QueueEngine engine;
  final SessionStore store;
  final Future<void> Function() playCurrent;

  late final DjRankerV2 _ranker = DjRankerV2(tagsOf: ctx.artistGraph.tagsOf);
  late final DjRefillPlanner _refill = DjRefillPlanner(
    ctx: ctx,
    library: library,
    engine: engine,
    store: store,
    ranker: _ranker,
  );
  List<TrackRecommendation>? _recsCache;
  String? _recsCacheKey;

  AppState get state => ctx.state;

  void _loadPreferences() {
    final raw = ctx.preferences.getString('djFeedback');
    if (raw != null) {
      try {
        state.djFeedback = DjFeedback.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } on FormatException {
        state.djFeedback = DjFeedback.empty;
      } on TypeError {
        state.djFeedback = DjFeedback.empty;
      }
    }
    state.djSeedArtists =
        ctx.preferences.getStringList('djSeedArtists') ?? const [];
  }

  Future<void> _saveFeedback(DjFeedback feedback) async {
    state.djFeedback = feedback;
    ++state.personalDjGeneration;
    ++state.recommendationDiscoveryGeneration;
    _recsCache = null;
    ctx.notify();
    await ctx.preferences.setString(
      'djFeedback',
      jsonEncode(feedback.toJson()),
    );
  }

  String _recommendationsKey() => [
    engine.signalRevision,
    ctx.artistGraph.revision,
    identityHashCode(state.tracks),
    state.tracks.length,
    state.favoriteIds.length,
    Object.hashAll(state.favoriteIds),
    state.playlists.map((p) => '${p.id}:${p.trackIds.join(',')}').join('|'),
    state.recentTracks.map((t) => t.id).join(','),
    jsonEncode(state.djFilters.toJson()),
    jsonEncode(state.djFeedback.toJson()),
    state.djSeedArtists.join(','),
    engine.currentTrack?.id ?? '',
  ].join('~');

  List<TrackRecommendation> get recommendations {
    final key = _recommendationsKey();
    if (key == _recsCacheKey && _recsCache != null) return _recsCache!;
    final result = recommendTracks(
      library: state.tracks,
      favoriteIds: state.favoriteIds,
      playlists: state.playlists,
      history: state.recentTracks,
      currentTrackId: engine.currentTrack?.id,
      filters: state.djFilters,
      disliked: state.djFeedback.disliked,
      vetoedArtists: state.djFeedback.vetoedArtists,
      seedArtists: state.djSeedArtists,
      events: state.djEvents,
      ranker: _ranker,
      graph: ctx.artistGraph,
    );
    _recsCacheKey = key;
    _recsCache = result;
    return result;
  }

  /// True when the user has no likes, playlists, plays or chosen artists yet.
  bool get djNeedsColdStart {
    final libraryIds = {for (final track in state.tracks) track.id};
    return state.djSeedArtists.isEmpty &&
        !state.favoriteIds.any(libraryIds.contains) &&
        state.recentTracks.isEmpty &&
        !state.playlists.any((p) => p.trackIds.any(libraryIds.contains));
  }

  List<String> get djSeedArtists => List.unmodifiable(state.djSeedArtists);
  List<Track> get dislikedTracks =>
      List.unmodifiable(state.djFeedback.disliked);
  List<String> get vetoedArtists =>
      List.unmodifiable(state.djFeedback.vetoedArtists);
  List<Map<String, Object?>> get djVetoRows => state.djFeedback.vetoRows();

  /// Seeds 3-5 artists so the profile is no longer cold.
  Future<void> setDjSeedArtists(List<String> artists) async {
    final unique = <String>[];
    for (final artist in artists) {
      final name = artist.trim();
      if (name.isEmpty || unique.contains(name)) continue;
      unique.add(name);
      if (unique.length == 5) break;
    }
    state.djSeedArtists = List.unmodifiable(unique);
    ++state.personalDjGeneration;
    ++state.recommendationDiscoveryGeneration;
    _recsCache = null;
    ctx.notify();
    await ctx.preferences.setStringList('djSeedArtists', unique);
    if (state.personalDjActive && state.playIntent) {
      unawaited(refillPersonalDjQueue(force: true));
    }
  }

  Future<void> dislikeTrack(Track track) =>
      _saveFeedback(state.djFeedback.withDislike(track));

  Future<void> undoDislike(Track track) =>
      _saveFeedback(state.djFeedback.withoutDislike(track));

  Future<void> vetoArtist(String artist) =>
      _saveFeedback(state.djFeedback.withArtistVeto(artist));

  Future<void> undoVetoArtist(String artist) =>
      _saveFeedback(state.djFeedback.withoutArtistVeto(artist));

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
    final hasUnqueuedRecommendation =
        [
          ...recommendations.map((item) => item.track),
          if (state.personalDjIncludeDiscovery)
            ...state.discoveredRecommendations,
        ].any(
          (track) =>
              _canRecommend(track) &&
              !recommendationTrackKeys(track).any(queuedKeys.contains),
        );
    return hasUnqueuedRecommendation || hasPlayableUpcomingQueue;
  }

  bool _canRecommend(Track track) =>
      library.isNativePlayable(track) &&
      state.djFilters.permits(track) &&
      permitsRecommendation(track, state.djFeedback);

  List<TrackRecommendation> get panelRecommendations {
    if (!state.personalDjActive) return recommendations;
    final seen = <String>{
      if (engine.currentTrack case final current?)
        ...recommendationTrackKeys(current),
    };
    final result = <TrackRecommendation>[];
    for (var i = 0; i < state.queue.length && result.length < 6; i++) {
      if (state.shuffle
          ? i == state.queueIndex || state.shufflePlayed.contains(i)
          : i <= state.queueIndex) {
        continue;
      }
      final track = state.queue[i];
      if (!library.isNativePlayable(track)) continue;
      final keys = recommendationTrackKeys(track);
      if (keys.any(seen.contains)) continue;
      seen.addAll(keys);
      result.add(
        TrackRecommendation(
          track: track,
          reason: state.personalDjReasons[track.id] ?? 'En tu cola',
        ),
      );
    }
    return result;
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
            state.djFeedback.excludes(track) ||
            keys.any(seenIds.contains) ||
            track.isPendingSpotifyMatch ||
            track.pageUrl == null) {
          continue;
        }
        seenIds.addAll(keys);
        fresh.add(track);
      }
      state.discoveredRecommendations = _rankDiscovered(fresh);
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

  /// Ranks the YouTube discovery results through v2, keeping only candidates
  /// related to the taste/seed. Fewer than six is fine: filler is not added.
  List<Track> _rankDiscovered(List<Track> fresh) {
    if (fresh.isEmpty) return const [];
    final profile = engine.tasteProfile();
    final signals = profile.signals ?? DjTasteSignals.empty;
    final byId = {for (final track in state.tracks) track.id: track};
    final stats = _ranker.tokenStats(state.tracks);
    final artistSignals = engine.djArtistSignals();
    final coherence = seedCoherence(
      features: profile.features,
      favoriteArtists: artistSignals.favorites,
      listenedArtists: artistSignals.listened,
      current: engine.currentTrack,
      graph: ctx.artistGraph,
    );
    final candidates = [
      for (var i = 0; i < fresh.length; i++)
        DjV2Candidate(
          DjCandidate(
            fresh[i],
            'Descubrimiento',
            prior: 1 / (1 + i / 3),
            bucket: RecBucket.discovery,
          ),
          scoreCoherence(
            fresh[i],
            coherence,
            decade: djDecade(fresh[i]),
            genres: ctx.artistGraph.tagsOf(fresh[i].artist),
          ),
        ),
    ];
    final result = _ranker.rank(
      candidates: candidates,
      profile: _ranker.profile(signals, stats, known: byId),
      tokenStats: stats,
      limit: 6,
      current: engine.currentTrack,
      recentKeys: {
        for (final track in state.recentTracks.take(20))
          ...recommendationTrackKeys(track),
      },
      blockedKeys: {
        for (final track in state.queue) ...recommendationTrackKeys(track),
      },
      dislikedKeys: state.djFeedback.dislikedKeys,
      recentArtists: artistSignals.skipped,
      coherenceThreshold: coherence.isEmpty ? 0 : djRelatedThreshold,
      lambda: 1 - state.djDiversity,
      seed: state.random.nextInt(1 << 30),
      // These are explicit search results, not a continuous mix: the artist
      // cap would cut a same-artist result set to two.
      perArtistCap: 6,
      perGenreCap: 0,
      perDecadeCap: 0,
      capWindow: 6,
    );
    return [for (final pick in result.picks) pick.track];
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
      if (!_canRecommend(track) || keys.any(seenKeys.contains)) {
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
    final djGeneration = state.personalDjGeneration;
    for (var index = 0; index < seedTracks.length; index++) {
      final playGeneration = state.playGeneration + 1;
      state.queueIndex = index;
      state.shufflePlayed.add(index);
      await playCurrent();
      if (state.disposed ||
          !state.personalDjActive ||
          state.personalDjGeneration != djGeneration ||
          state.playGeneration > playGeneration ||
          !state.playIntent) {
        return;
      }
      if (state.error == null && state.loadedTrackId == seedTracks[index].id) {
        if (engine.upcomingCount < djRefillThreshold) {
          return; // playCurrent already starts the background refill.
        }
        // A full seed batch is above the normal low-water mark.
        unawaited(refillPersonalDjQueue(force: true));
        return;
      }
    }
    state.playIntent = false;
    state.loadedTrackId = null;
    stopPersonalDj();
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

  Future<void> performPersonalDjRefill(int generation) =>
      _refill.perform(generation);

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
