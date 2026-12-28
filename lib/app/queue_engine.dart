import 'dart:async';
import 'dart:math';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/queue/domain/queue_policy.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_feedback.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart'
    as api
    show seedCoherence;
import 'package:aurora_music/features/sources/application/spotify_metadata_provider.dart';
import 'package:aurora_music/features/sources/application/spotify_recs.dart';
import 'package:aurora_music/features/sources/application/youtube_match.dart';
import 'package:aurora_music/features/sources/data/innertube_source.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/session_store.dart';

/// Queue refill, suggestion engine and the taste/DJ signal helpers.
class QueueEngine {
  QueueEngine(this.ctx, this.library, this.store);

  final AppContext ctx;
  final LibraryStore library;
  final SessionStore store;

  AppState get state => ctx.state;

  Track? get currentTrack =>
      state.queueIndex >= 0 && state.queueIndex < state.queue.length
      ? state.queue[state.queueIndex]
      : null;

  int get upcomingCount => state.shuffle
      ? state.queue.length - state.shufflePlayed.length
      : state.queue.length - state.queueIndex - 1;

  bool get canAutoRefill =>
      state.autoRefill &&
      !state.disposed &&
      !state.jamPlaybackActive &&
      state.repeat != RepeatMode.one &&
      (state.personalDjActive || state.repeat == RepeatMode.off) &&
      state.queue.isNotEmpty &&
      state.queueIndex >= 0;

  void setAutoRefill(bool value) {
    state.autoRefill = value;
    unawaited(ctx.preferences.setBool('autoRefill', value));
    ctx.notify();
  }

  /// Safety net: the queue never ends. Keeps up to [target] tracks ahead by
  /// appending at the end (never reorders or removes what the user queued).
  /// Engine -> library -> favorites -> repeat what played; never repeats a
  /// followed artist. Also active with the personal DJ.
  Future<void> refillQueue({int target = kQueueLookahead}) {
    if (!canAutoRefill || upcomingCount >= target) {
      return state.refillFuture ?? Future.value();
    }
    return state.refillFuture ??= fillQueue(
      target: target,
      allowed: () => canAutoRefill,
    ).whenComplete(() => state.refillFuture = null);
  }

  /// Keep playback moving while a network refill is still in flight.
  bool queueLocalContinuation() {
    if (!canAutoRefill || upcomingCount > 0) return false;
    final seen = state.queue.expand(recommendationTrackKeys).toSet();
    final recent = state.recentTracks
        .take(20)
        .expand(recommendationTrackKeys)
        .toSet();
    Track? older;
    for (final track in state.tracks) {
      if (!library.isNativePlayable(track) ||
          !state.djFilters.permits(track) ||
          !permitsRecommendation(track, state.djFeedback)) {
        continue;
      }
      final keys = recommendationTrackKeys(track);
      if (keys.any(seen.contains)) continue;
      if (keys.any(recent.contains)) {
        older ??= track;
        continue;
      }
      older = track;
      break;
    }
    if (older == null) return false;
    state.queue.add(older);
    state.autoAddedIds.add(older.id);
    return true;
  }

  /// Artists from user signals: favorites, skipped (last 30 events) and fully
  /// listened (last 10). Events for tracks outside the library use the artist
  /// stored in the event.
  ({Set<String> favorites, Set<String> skipped, Set<String> listened})
  djArtistSignals() {
    final byId = {for (final t in state.tracks) t.id: t};
    String artistOf(DjEvent e) => switch (byId[e.trackId]) {
      final t? => djPrimaryArtist(t),
      null => e.artist,
    };
    final events = state.djEvents.reversed.take(30).toList();
    return (
      favorites: {
        for (final id in state.favoriteIds)
          if (byId[id] case final t?) djPrimaryArtist(t),
      }..remove(''),
      skipped: {
        for (final e in events)
          if (e.signal == DjSignal.skip) artistOf(e),
      }..remove(''),
      listened: {
        for (final e
            in events.where((e) => e.signal == DjSignal.complete).take(10))
          artistOf(e),
      }..remove(''),
    );
  }

  /// Coherence context of the current seed (without the queue: it does not
  /// drift).
  CoherenceContext seedCoherence(TasteProfile profile) {
    final signals = djArtistSignals();
    return api.seedCoherence(
      features: profile.features,
      favoriteArtists: signals.favorites,
      listenedArtists: signals.listened,
      current: currentTrack,
      graph: ctx.artistGraph,
    );
  }

  CoherenceResult coherenceOf(Track t, CoherenceContext context) =>
      scoreCoherence(
        t,
        context,
        decade: djDecade(t),
        genres: ctx.artistGraph.tagsOf(djPrimaryArtist(t)),
      );

  /// Shared recommendation engine (also used by Jam); created only once.
  SuggestionsApi get suggestionsApi {
    final existing = state.suggestionsApi;
    if (existing != null) return existing;
    final matcher = YoutubeMatcher(
      search: (q, k) => ctx.source.searchPage(q, k).then((p) => p.tracks),
    );
    // With FMTracker active, its recommendations lead (DJ and Jam).
    final mix = {...defaultRecMix};
    void syncMix() =>
        mix[RecBucket.fmtracker] = ctx.fmtracker?.canRecommend == true
        ? 0.40
        : defaultRecMix[RecBucket.fmtracker]!;
    syncMix();
    ctx.fmtracker?.addListener(syncMix);
    return state.suggestionsApi = SuggestionsApi(
      graph: ctx.artistGraph,
      mix: mix,
      sources: ctx.source is InnerTubeSource
          ? [
              ...spotifyRecSources(
                catalog: ProviderSpotifyCatalog(SpotifyMetadataProvider()),
                matcher: matcher,
              ),
              if (ctx.fmtracker != null) ctx.fmtracker!.recSource(matcher),
            ]
          : const [],
    );
  }

  /// Replaces the suggestion engine (tests).
  set suggestionsApi(SuggestionsApi api) => state.suggestionsApi = api;

  /// Taste profile of THIS device (never leaves the machine).
  ParticipantTaste get selfTaste => ParticipantTaste('self', tasteProfile());

  /// Local engine suggestions (same coherence filter for the DJ and autoplay).
  /// A failure or timeout does not turn anything off: a discreet notice is
  /// recorded, the call is retried with growing backoff and the caller falls
  /// back to local tracks. YouTube radio (related) enters as one more engine
  /// source, mixed by bucket (`mix`) and filtered like the rest.
  Future<List<Suggestion>> engineSuggestions({int limit = 12}) async {
    final current = currentTrack;
    final recent = state.recentTracks
        .take(20)
        .expand(recommendationTrackKeys)
        .toSet();
    final extra = <DjCandidate>[];
    final taste = selfTaste;
    final signals = djArtistSignals();
    // Radio alone (engine down or waiting): only what relates to the seed; if
    // nothing does, the 3 most coherent. Never empty when there is radio.
    List<Suggestion> radioOnly() {
      final coh = seedCoherence(taste.profile);
      final scored = [
        for (final c in extra) (c: c, r: coherenceOf(c.track, coh)),
      ];
      var keep = [
        for (final s in scored)
          if (coh.isEmpty || s.r.score >= djRelatedThreshold) s,
      ];
      if (keep.isEmpty) {
        keep = ([
          ...scored,
        ]..sort((a, b) => b.r.score.compareTo(a.r.score))).take(3).toList();
      }
      return [
        for (final s in keep)
          Suggestion(
            s.c.track,
            s.c.reason,
            '',
            bucket: RecBucket.radio,
            coherence: s.r.score,
            coherenceReason: s.r.reason,
          ),
      ];
    }

    try {
      final src = ctx.source;
      final id = current?.id.startsWith('yt:') == true
          ? current!.id.substring(3)
          : null;
      if (src is InnerTubeSource && id != null) {
        try {
          final related = await src
              .related(id)
              .timeout(const Duration(seconds: 4));
          for (var i = 0; i < related.length; i++) {
            extra.add(
              DjCandidate(
                related[i],
                'Radio de YouTube',
                prior: 0.5 / (1 + i / 5),
                bucket: RecBucket.radio,
              ),
            );
          }
          // Co-listening: artists that repeat in the radio are neighbors.
          ctx.artistGraph.learnCoListened(
            djPrimaryArtist(current!),
            related.map(djPrimaryArtist),
          );
        } catch (_) {}
      }
      // YouTube radio as a fallback if the local engine fails or is waiting.
      final retryAt = state.engineRetryAt;
      if (retryAt != null && DateTime.now().isBefore(retryAt)) {
        return radioOnly();
      }
      final picks = await suggestionsApi
          .getSuggestions(
            SessionContext(
              participants: [taste],
              mode: state.djMode,
              current: current,
              library: state.tracks,
              recentKeys: recent,
              queueTail: state.queue
                  .skip(max(0, state.queue.length - 3))
                  .toList(),
              favoriteArtists: signals.favorites,
              skippedArtists: signals.skipped,
              listenedArtists: signals.listened,
              filters: state.djFilters,
              extraCandidates: extra,
              limit: limit,
              heardShare: djHeardShare(state.djMode),
              dislikedKeys: state.djFeedback.dislikedKeys,
            ),
          )
          .timeout(state.refillEngineTimeout);
      state.engineFailures = 0;
      state.engineRetryAt = null;
      if (state.personalDjActive &&
          state.personalDjError == AppState.engineDownNotice) {
        state.personalDjError = null;
        ctx.notify();
      }
      return picks;
    } catch (_) {
      state.engineFailures++;
      state.engineRetryAt = DateTime.now().add(
        Duration(seconds: min(120, 5 << min(state.engineFailures - 1, 5))),
      );
      if (state.personalDjActive && !state.disposed) {
        state.personalDjError = AppState.engineDownNotice;
        ctx.notify();
      }
      return radioOnly();
    }
  }

  /// Fills up to [target] tracks ahead. [priority] (for example more songs by
  /// the Spotify artist) enters before the engine; [fallbacks] false = engine
  /// and priority only (no library or repeats). Inserts at [insertAt] (default
  /// end) and drops whatever is already in the queue.
  Future<void> fillQueue({
    required int target,
    required bool Function() allowed,
    Future<List<Track>> Function()? priority,
    bool fallbacks = true,
    int Function()? insertAt,
  }) async {
    if (!allowed() || upcomingCount >= target) return;
    final current = currentTrack;
    final before = {for (final t in state.queue) t.id};
    final recent = state.recentTracks
        .take(20)
        .expand(recommendationTrackKeys)
        .toSet();
    final picked = <Track>[];
    int need() =>
        target - (state.queue.length - state.queueIndex - 1) - picked.length;
    // Per-artist cap in what comes next (~30%): a seed from a single artist
    // cannot fill the queue; it mixes with others from the profile and new
    // ones.
    final perArtist = <String, int>{};
    for (final t in state.queue.skip(max(0, state.queueIndex + 1))) {
      perArtist.update(djPrimaryArtist(t), (n) => n + 1, ifAbsent: () => 1);
    }
    final artistCap = max(2, (target * 0.3).ceil());
    late final skipped = djArtistSignals().skipped;
    late final at = (insertAt?.call() ?? state.queue.length).clamp(
      0,
      state.queue.length,
    );
    String previous(int distance) {
      final back = picked.length - distance;
      if (back >= 0) return djPrimaryArtist(picked[back]);
      return at + back >= 0 ? djPrimaryArtist(state.queue[at + back]) : '';
    }

    void takeOnce(
      Iterable<Track> pool,
      int pass, {
      bool allowRecent = false,
      bool reuse = false,
    }) {
      final seen = {
        for (final t in [if (!reuse) ...state.queue, ...picked])
          ...recommendationTrackKeys(t),
      };
      {
        for (final t in pool) {
          if (need() <= 0) return;
          final keys = recommendationTrackKeys(t);
          if (!library.isNativePlayable(t) ||
              !permitsRecommendation(t, state.djFeedback) ||
              keys.any(seen.contains) ||
              (!allowRecent && keys.any(recent.contains))) {
            continue;
          }
          final artist = djPrimaryArtist(t);
          if (pass < 3 && skipped.contains(artist)) continue;
          if (artist.isNotEmpty) {
            if (pass < 2 && (perArtist[artist] ?? 0) >= artistCap) continue;
            if (pass < 2 && previous(1) == artist) continue;
            if (pass == 0 && previous(2) == artist) continue;
          }
          perArtist.update(artist, (n) => n + 1, ifAbsent: () => 1);
          picked.add(t);
          seen.addAll(keys);
        }
      }
    }

    // One group of sources: all with the strict artist rule first, then
    // relaxed only if needed (otherwise the first source repeated an artist
    // before the library could add variety).
    void take(
      List<Iterable<Track>> pools, {
      bool allowRecent = false,
      bool reuse = false,
    }) {
      for (var pass = 0; pass < 4 && need() > 0; pass++) {
        for (final pool in pools) {
          takeOnce(pool, pass, allowRecent: allowRecent, reuse: reuse);
        }
      }
    }

    final lead = priority == null
        ? const <Track>[]
        : await priority().catchError((Object _) => const <Track>[]);
    if (!allowed() || need() <= 0) return;
    final engine = await engineSuggestions(limit: min(30, max(12, 2 * need())));
    if (!allowed() || need() <= 0) return;
    // Interleave: priority and engine, so the same source is not chained.
    final mixed = <Track>[];
    final picks = [for (final s in engine) s.track];
    for (var i = 0; i < max(lead.length, picks.length); i++) {
      if (i < picks.length) mixed.add(picks[i]);
      if (i < lead.length) mixed.add(lead[i]);
    }
    takeOnce(mixed, 0);
    if (!fallbacks || need() <= 0) {
      if (need() > 0) take([mixed]);
      await _commitFill(picked, before, allowed, insertAt);
      return;
    }
    // Library fallback: first what is coherent with the seed (stable order:
    // Dart's `sort` is not, so break ties by position).
    final coh = seedCoherence(tasteProfile());
    final scores = [for (final t in state.tracks) coherenceOf(t, coh).score];
    final order = List.generate(state.tracks.length, (i) => i)
      ..sort((a, b) {
        final c = scores[b].compareTo(scores[a]);
        return c != 0 ? c : a.compareTo(b);
      });
    take([
      mixed,
      [for (final i in order) state.tracks[i]],
    ]);
    if (need() > 0) {
      final favorites = state.tracks.where(
        (t) => state.favoriteIds.contains(t.id),
      );
      take([favorites, state.tracks], allowRecent: true);
    }
    // Last resort: repeat what already played before going silent.
    if (picked.isEmpty && upcomingCount == 0 && current != null) {
      take(
        [
          [...state.queue.take(state.queueIndex), current],
        ],
        allowRecent: true,
        reuse: true,
      );
    }
    await _commitFill(picked, before, allowed, insertAt);
  }

  Future<void> _commitFill(
    List<Track> picked,
    Set<String> before,
    bool Function() allowed,
    int Function()? insertAt,
  ) async {
    if (picked.isEmpty || !allowed()) return;
    // Another refill may have run during the waits: no duplicates.
    final fresh = [
      for (final t in picked)
        if (permitsRecommendation(t, state.djFeedback) &&
            (before.contains(t.id) ||
                !state.queue.any((q) => recommendationTracksMatch(q, t))))
          t,
    ];
    if (fresh.isEmpty) return;
    state.queue.insertAll(
      (insertAt?.call() ?? state.queue.length).clamp(0, state.queue.length),
      fresh,
    );
    state.autoAddedIds.addAll(fresh.map((t) => t.id));
    await store.saveQueue();
    ctx.notify();
  }

  /// Embeds tracks into the local vector store once per session.
  Future<void> embedDjTracks(Iterable<Track> items) async {
    final fresh = [
      for (final track in items)
        if (state.djEmbeddedIds.add(track.id))
          (track: track, vector: embedDjTrack(track)),
    ];
    if (fresh.isEmpty || state.disposed) return;
    try {
      await ctx.database.upsertTrackVectors(fresh);
    } catch (_) {
      // The store is an optimisation; the DJ keeps working without it.
      for (final entry in fresh) {
        state.djEmbeddedIds.remove(entry.track.id);
      }
    }
  }

  int? _djSignalGeneration;
  int _signalRevision = 0;
  int get signalRevision => _signalRevision;

  void recordDjSignal(DjSignal signal) {
    final track = currentTrack;
    if (track == null || state.loadedTrackId != track.id) return;
    // One signal per playback: duplicate completion events must not skew taste.
    if (_djSignalGeneration == state.playGeneration) return;
    _djSignalGeneration = state.playGeneration;
    _signalRevision++;
    final duration = state.jamPlaybackActive
        ? Duration.zero
        : ctx.audio.duration;
    final position = state.jamPlaybackActive
        ? Duration.zero
        : ctx.audio.position;
    final complete = signal == DjSignal.complete;
    final fraction = complete
        ? 1.0
        : duration > Duration.zero
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    state.djEvents = [
      ...state.djEvents,
      DjEvent(
        signal,
        track.id,
        DateTime.now(),
        artist: djPrimaryArtist(track),
        heardSeconds: position.inMilliseconds / 1000,
        fractionHeard: fraction,
      ),
    ];
    if (state.djEvents.length > djMaxEvents) {
      state.djEvents = state.djEvents.sublist(
        state.djEvents.length - djMaxEvents,
      );
    }
    unawaited(
      ctx.preferences
          .setStringList('djEvents', [
            for (final e in state.djEvents) e.encode(),
          ])
          .then((_) {}, onError: (Object _) {}),
    );
    unawaited(embedDjTracks([track]));
  }

  TasteProfile tasteProfile() {
    final byId = {for (final track in state.tracks) track.id: track};
    final seedKeys = {
      for (final artist in state.djSeedArtists) coherenceNorm(artist),
    };
    final seedTracks = [
      for (final track in state.tracks)
        if (seedKeys.contains(coherenceNorm(djPrimaryArtist(track)))) track,
    ];
    return buildTasteProfile(
      favorites: [for (final id in state.favoriteIds) ?byId[id], ...seedTracks],
      playlistTracks: [
        for (final id in state.playlists.expand((p) => p.trackIds).toSet())
          ?byId[id],
      ],
      history: state.recentTracks,
      events: state.djEvents,
      known: byId,
      now: DateTime.now(),
      disliked: state.djFeedback.disliked,
      vetoedArtists: state.djFeedback.vetoedArtists,
    );
  }
}
