import 'dart:async';
import 'dart:io';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/sources/domain/youtube_request_policy.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/dj_coordinator.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/playback_lifecycle.dart';
import 'package:aurora_music/app/queue_engine.dart';
import 'package:aurora_music/app/session_store.dart';
import 'package:aurora_music/app/settings_coordinator.dart';

/// Playback: starting tracks, advancing, recovery and the Jam hand-off.
class PlaybackController {
  PlaybackController(
    this.ctx,
    this.library,
    this.store,
    this.engine,
    this.dj,
    this.settings,
    this.lifecycle,
    this.resolveAudioMatch,
  );

  final AppContext ctx;
  final LibraryStore library;
  final SessionStore store;
  final QueueEngine engine;
  final DjCoordinator dj;
  final SettingsCoordinator settings;
  final PlaybackLifecycle lifecycle;
  final Future<Track?> Function(Track) resolveAudioMatch;

  AppState get state => ctx.state;

  Track? get currentTrack =>
      state.queueIndex >= 0 && state.queueIndex < state.queue.length
      ? state.queue[state.queueIndex]
      : null;

  Track? get nowTrack =>
      state.jamPlaybackActive ? state.jamNowPlaying : currentTrack;

  /// With [replaceQueue] false, keep manual picks ahead of the remaining
  /// search results. An active DJ keeps control of its own queue.
  Future<void> playTrack(
    Track track, {
    List<Track>? context,
    bool replaceQueue = true,
  }) async {
    if (state.localPlaybackBlocked) return;
    // Manually picking a single track (replaceQueue false) does not turn the
    // DJ off or replace its queue; only replacing the queue stops it.
    if (state.personalDjActive && replaceQueue) dj.stopPersonalDj();
    await playTrackInternal(
      track,
      context: context,
      replaceQueue: replaceQueue,
    );
  }

  Future<void> playTrackInternal(
    Track track, {
    List<Track>? context,
    bool replaceQueue = true,
  }) async {
    state.playIntent = true;
    state.expiryRetries = 0;
    if (replaceQueue) state.sleepAtTrackEnd = false;
    final remembered = {for (final item in state.tracks) item.id: item};
    Track preferred(Track incoming) {
      final saved = remembered[incoming.id];
      if (saved == null) return incoming;
      if (!saved.isLocal && saved.pageUrl == null && incoming.pageUrl != null) {
        return saved.copyWith(
          pageUrl: incoming.pageUrl,
          spotifyMatchPending: false,
        );
      }
      return saved;
    }

    final selected = preferred(track);
    final seen = <String>{};
    if (!replaceQueue) {
      // What played stays; from what is ahead only the manually queued (or the
      // DJ queue) remains: the rest of the previous playlist/radio is dropped
      // so it does not come back. The refill in playCurrent fills gaps.
      final head =
          state.queueIndex >= 0 && state.queueIndex < state.queue.length
          ? state.queueIndex + 1
          : 0;
      final ahead = [
        for (final t in state.queue.skip(head))
          if (t.id != selected.id &&
              !recommendationTracksMatch(t, selected) &&
              (state.personalDjActive || state.manualQueuedIds.contains(t.id)))
            t,
      ];
      if (!state.personalDjActive && context != null && context.isNotEmpty) {
        seen.addAll(recommendationTrackKeys(selected));
        for (final item in ahead) {
          seen.addAll(recommendationTrackKeys(item));
        }
        final start = context.indexWhere((item) => item.id == selected.id) + 1;
        for (var i = 0; i < context.length; i++) {
          final candidate = context[(start + i) % context.length];
          final item = preferred(candidate);
          final keys = recommendationTrackKeys(item);
          if (keys.any(seen.contains)) continue;
          seen.addAll(keys);
          ahead.add(item);
        }
      }
      state.queue = [...state.queue.take(head), selected, ...ahead];
      state.queueIndex = head;
      state.autoAddedIds.remove(selected.id);
      state.manualQueuedIds.remove(selected.id);
      state.shuffleHistory.clear();
      state.shufflePlayed
        ..clear()
        ..add(state.queueIndex);
      state.resumePosition = Duration.zero;
      await playCurrent();
      return;
    }
    state.queue = [];
    state.autoAddedIds.clear();
    state.manualQueuedIds.clear();
    for (final candidate in context?.isNotEmpty == true ? context! : [track]) {
      final item = preferred(candidate);
      if (item.id != selected.id && recommendationTracksMatch(item, selected)) {
        continue;
      }
      final keys = recommendationTrackKeys(item);
      if (keys.any(seen.contains)) continue;
      seen.addAll(keys);
      state.queue.add(item);
    }
    state.queueIndex = state.queue.indexWhere((item) => item.id == selected.id);
    if (state.queueIndex < 0) {
      state.queue.insert(0, selected);
      state.queueIndex = 0;
    }
    state.shuffleHistory.clear();
    state.shufflePlayed
      ..clear()
      ..add(state.queueIndex);
    state.resumePosition = Duration.zero;
    await playCurrent();
  }

  Future<void> playQueueAt(int index) async {
    if (state.localPlaybackBlocked) return;
    if (index < 0 || index >= state.queue.length) return;
    state.playIntent = true;
    state.expiryRetries = 0;
    state.queueIndex = index;
    state.resumePosition = Duration.zero;
    state.shuffleHistory.clear();
    state.shufflePlayed
      ..clear()
      ..add(index);
    await playCurrent();
  }

  Future<void> playCurrent({bool fromRecovery = false}) async {
    final autoAdvance = state.autoAdvance;
    state.autoAdvance = false;
    if (state.localPlaybackBlocked) return;
    if (!state.audioInitialized) {
      state.playIntent = false;
      ctx.report(
        StateError('El audio no está preparado. Reintenta iniciar Aurora.'),
      );
      return;
    }
    if (!fromRecovery) cancelRecovery();
    final selected = currentTrack;
    if (selected == null) return;
    var track = selected;
    final generation = ++state.playGeneration;
    if (!fromRecovery) cancelPendingResolution();

    if (track.isPendingSpotifyMatch) {
      state.playIntent = false;
      state.recoverableRemoteTrackId = null;
      state.busy = true;
      ctx.notify();
      try {
        try {
          await ctx.audio.stop();
        } catch (_) {}
        if (generation != state.playGeneration || state.disposed) return;
        state.loadedTrackId = null;
        state.loadedAudioInput = null;
        state.usingRemote = false;
        ctx.report(
          StateError(
            'Esta canción de Spotify aún no tiene una coincidencia. '
            'Abre la biblioteca y elige su video de YouTube.',
          ),
        );
      } finally {
        if (generation == state.playGeneration) {
          state.busy = false;
          ctx.notify();
        }
      }
      return;
    }
    if (state.recoveryTrackId != track.id) {
      state.recoveryTrackId = track.id;
      state.expiryRetries = 0;
    }
    state.busy = true;
    state.error = null;
    state.loadedTrackId = null;
    ctx.notify();
    try {
      await ctx.audio.interrupt();
      if (generation != state.playGeneration || state.disposed) return;
      state.loadedAudioInput = null;
      final knownIds = state.tracks.map((item) => item.id).toSet();
      for (final item in List<Track>.of(state.queue)) {
        if (!knownIds.add(item.id)) continue;
        await library.remember(item);
        if (generation != state.playGeneration || state.disposed) return;
      }
      if (generation != state.playGeneration || state.disposed) return;
      if (library.needsSharedMatch(track)) {
        final resolved = await resolveAudioMatch(track);
        if (generation != state.playGeneration || state.disposed) return;
        if (resolved == null || resolved.pageUrl == null && !resolved.isLocal) {
          throw StateError('No se encontró el audio de la canción compartida.');
        }
        track = resolved;
      }
      final trackId = track.id;
      final remembered = state.tracks
          .where((item) => item.id == trackId)
          .firstOrNull;
      final local = track.localPath ?? remembered?.localPath;
      final availableLocally = local != null && await File(local).exists();
      if (generation != state.playGeneration || state.disposed) return;
      state.usingRemote = !availableLocally;
      if (!availableLocally && track.pageUrl == null) {
        throw StateError(
          'El archivo ya no está disponible. Vuelve a importarlo.',
        );
      }
      if (!availableLocally && ctx.source.supportsPlaybackCache) {
        final page = Uri.tryParse(track.pageUrl ?? '');
        final videoId = page?.host == 'youtu.be'
            ? page?.pathSegments.firstOrNull
            : page?.queryParameters['v'];
        if (videoId != null &&
            RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId)) {
          state.pendingResolveVideoId = videoId;
        }
      }
      var resolved = availableLocally
          ? ResolvedAudio(input: local, duration: track.duration)
          : await ctx.source.resolve(track);
      if (generation != state.playGeneration || state.disposed) return;
      state.pendingResolveVideoId = null;
      state.loadedAudioInput = resolved.input;
      // Before load so the system session never shows the previous track.
      lifecycle.publishMetadata(track);
      try {
        await ctx.audio.load(resolved, start: state.resumePosition);
      } catch (loadError) {
        // The CDN can refuse one URL (410 from the loopback proxy, expiry): a
        // fresh resolve usually lands on another URL, so retry once.
        if (availableLocally ||
            fromRecovery ||
            generation != state.playGeneration ||
            state.disposed ||
            !lifecycle.isRecoverableStreamError('$loadError')) {
          rethrow;
        }
        ctx.source.invalidateResolvedAudio(track);
        resolved = await ctx.source.resolve(track);
        if (generation != state.playGeneration || state.disposed) return;
        state.loadedAudioInput = resolved.input;
        await ctx.audio.load(resolved, start: state.resumePosition);
      }
      if (generation != state.playGeneration || state.disposed) return;
      state.resumePosition = Duration.zero;
      state.loadedTrackId = track.id;
      if (!await lifecycle.activateControls()) {
        throw StateError(
          'Otra aplicación está usando el audio. Intenta reproducir de nuevo.',
        );
      }
      if (generation != state.playGeneration || state.disposed) return;
      await ctx.audio.play();
      if (generation != state.playGeneration || state.disposed) return;
      state.recoverableRemoteTrackId = state.usingRemote ? track.id : null;
      final readyTrack = ctx.audio.duration > Duration.zero
          ? track.copyWith(duration: ctx.audio.duration, localPath: local)
          : track;
      if (generation == state.playGeneration &&
          state.queueIndex >= 0 &&
          state.queueIndex < state.queue.length) {
        state.queue[state.queueIndex] = readyTrack;
      }
      await library.remember(readyTrack);
      if (generation != state.playGeneration || state.disposed) return;
      lifecycle.publishMetadata(readyTrack);
      // History and memory wait until it really plays (confirmPlay): a track
      // that fails to open does not count as listened.
      state.pendingPlay = readyTrack;
      state.pendingPlayGeneration = generation;
      await store.saveQueue();
      state.failedSkips = 0;
      unawaited(settings.updateAccent(track));
    } catch (exception) {
      if (generation == state.playGeneration) {
        ctx.report(exception);
        // A track that does not resolve must not park the queue (often from the
        // DJ); skip to the next one, with a cap to avoid a loop.
        if (state.playIntent &&
            autoAdvance &&
            !fromRecovery &&
            state.failedSkips < 3 &&
            hasNextToAdvance) {
          state.failedSkips++;
          unawaited(next(fromCompletion: true));
        }
      }
    } finally {
      if (generation == state.playGeneration) {
        state.pendingResolveVideoId = null;
        state.busy = state.recovering && fromRecovery;
        ctx.notify();
        // With less than kQueueLookahead ahead, the continuation is prepared
        // (DJ and safety net).
        // state.playIntent, not audio.isPlaying: on Android/web that state
        // arrives later by event and the refill was skipped until the end.
        if (state.loadedTrackId == track.id && state.playIntent) {
          unawaited(topUpQueue());
        }
      }
    }
  }

  /// The DJ proposes first; the safety net covers whatever is missing.
  Future<void> topUpQueue() async {
    await dj.refillPersonalDjQueue();
    await engine.refillQueue();
  }

  /// Suspend personal playback before Jam starts using [audio].
  Future<void> beginJamPlayback() async {
    if (state.localPlaybackBlocked) return;
    if (state.loadedTrackId != null) {
      state.resumePosition = ctx.audio.position;
    }
    state.jamPlaybackActive = true;
    state.playIntent = false;
    cancelRecovery();
    cancelPendingResolution();
    ++state.playGeneration;
    state.busy = false;
    dj.stopPersonalDj();
    await ctx.audio.pause();
    lifecycle.clearControlsTrack();
    ctx.notify();
  }

  /// Release Jam audio. The Jam bridge restores its captured personal session.
  Future<void> endJamPlayback() async {
    if (!state.jamPlaybackActive) return;
    try {
      await ctx.audio.stop();
    } finally {
      state.loadedTrackId = null;
      state.loadedAudioInput = null;
      state.recoverableRemoteTrackId = null;
      state.usingRemote = false;
      state.playIntent = false;
      state.jamPlaybackActive = false;
      state.jamNowPlaying = null;
      lifecycle.updateControlsTrack(currentTrack);
      ctx.notify();
    }
  }

  Future<void> resumePlayback() async {
    if (state.localPlaybackBlocked) return;
    if (currentTrack == null) return;
    state.playIntent = true;
    if (state.loadedTrackId != currentTrack!.id ||
        ctx.audio.lastError != null) {
      if (ctx.audio.lastError != null) {
        state.resumePosition = ctx.audio.position > Duration.zero
            ? ctx.audio.position
            : state.resumePosition;
        state.expiryRetries = 0;
      }
      await playCurrent();
      return;
    }
    try {
      final generation = state.playGeneration;
      if (!await lifecycle.activateControls()) return;
      if (generation != state.playGeneration || state.disposed) return;
      await ctx.audio.play();
      if (state.personalDjActive) unawaited(dj.refillPersonalDjQueue());
    } catch (exception) {
      ctx.report(exception);
    }
  }

  Future<void> recoverExpiredStream() async {
    final trackId = currentTrack?.id;
    final occurrence = state.queueIndex;
    final recoveryGeneration = ++state.recoveryGeneration;
    final failedError = ctx.audio.lastError;
    final resumePosition = ctx.audio.position > Duration.zero
        ? ctx.audio.position
        : state.resumePosition;
    if (trackId == null || state.playGeneration == 0) return;
    state.recovering = true;
    state.busy = true;
    ctx.notify();
    state.resumePosition = resumePosition;
    var exhausted = false;
    try {
      while (state.expiryRetries < AppState.maxStreamRecoveryAttempts) {
        state.expiryRetries++;
        await Future<void>.delayed(Duration(seconds: 2 * state.expiryRetries));
        if (recoveryGeneration != state.recoveryGeneration ||
            occurrence != state.queueIndex ||
            currentTrack?.id != trackId ||
            !state.playIntent ||
            state.disposed) {
          return;
        }
        state.resumePosition = resumePosition;
        ctx.source.invalidateResolvedAudio(currentTrack!);
        await playCurrent(fromRecovery: true);
        if (recoveryGeneration != state.recoveryGeneration ||
            occurrence != state.queueIndex ||
            currentTrack?.id != trackId ||
            !state.playIntent ||
            state.disposed) {
          return;
        }
        if (state.loadedTrackId == trackId &&
            ctx.audio.isPlaying &&
            ctx.audio.lastError == null) {
          state.recoveryProgressPosition = ctx.audio.position;
          if (state.error == failedError) state.error = null;
          ctx.notify();
          return;
        }
        if (state.error != null &&
            const {
              YouTubeFailure.blocked,
              YouTubeFailure.accessDenied,
            }.contains(YouTubeRequestPolicy.classify(state.error!))) {
          return;
        }
      }
      exhausted = true;
    } finally {
      if (recoveryGeneration == state.recoveryGeneration) {
        state.recovering = false;
        state.busy = false;
        ctx.notify();
      }
    }
    if (exhausted &&
        resumePosition < AppState.openFailureWindow &&
        recoveryGeneration == state.recoveryGeneration &&
        occurrence == state.queueIndex &&
        currentTrack?.id == trackId &&
        !state.disposed) {
      lifecycle.skipUnopenableStream();
    }
  }

  void cancelRecovery() {
    ++state.recoveryGeneration;
    state.recovering = false;
  }

  void cancelPendingResolution() {
    final videoId = state.pendingResolveVideoId;
    state.pendingResolveVideoId = null;
    if (videoId != null) {
      unawaited(
        ctx.source.cancel('resolve:$videoId').catchError((Object _) {}),
      );
    }
  }

  Future<void> togglePlayback() async {
    if (state.localPlaybackBlocked) return;
    if (state.playIntent &&
        (ctx.audio.isPlaying || state.busy || state.recovering)) {
      await pausePlayback();
      await store.saveQueue();
    } else {
      await resumePlayback();
    }
  }

  Future<void> pausePlayback() async {
    if (state.localPlaybackBlocked) return;
    state.playIntent = false;
    cancelRecovery();
    cancelPendingResolution();
    ++state.playGeneration;
    state.busy = false;
    await ctx.audio.pause();
    ctx.notify();
  }

  /// Real end of the queue (no tracks to add): notify and keep the DJ alive.
  Future<void> endOfQueue() async {
    if (state.tracks.isEmpty && state.autoRefill) {
      state.error = 'No hay más canciones: añade música a tu biblioteca.';
    }
    await stopPlayback(keepDj: true);
  }

  Future<void> stopPlayback({
    bool keepDj = false,
    bool keepPosition = false,
  }) async {
    if (state.jamPlaybackActive || state.spotifyEnabled) return;
    if (!keepDj) dj.stopPersonalDj();
    final position = keepPosition
        ? (state.loadedTrackId == null
              ? state.resumePosition
              : ctx.audio.position)
        : Duration.zero;
    ++state.playGeneration;
    state.sleepAtTrackEnd = false;
    state.pendingPlay = null;
    state.playIntent = false;
    cancelRecovery();
    cancelPendingResolution();
    state.busy = false;
    state.recoverableRemoteTrackId = null;
    await ctx.audio.stop();
    state.loadedAudioInput = null;
    lifecycle.clearControlsTrack();
    state.loadedTrackId = null;
    state.resumePosition = position;
    await store.saveQueue();
    ctx.notify();
  }

  Future<void> seek(Duration position) async {
    if (state.localPlaybackBlocked) return;
    if (state.loadedTrackId == null) return;
    try {
      await ctx.audio.seek(position);
      await store.saveQueue();
    } catch (exception) {
      ctx.report(exception);
    }
  }

  Future<void> onCompleted() async {
    if (state.localPlaybackBlocked) return;
    if (!state.playIntent || state.disposed) return;
    final duration = ctx.audio.duration;
    if (duration > Duration.zero &&
        ctx.audio.position + const Duration(seconds: 2) < duration) {
      return;
    }
    engine.recordDjSignal(DjSignal.complete);
    if (state.pendingPlayGeneration == state.playGeneration) {
      await lifecycle.confirmPlay();
    }
    if (state.sleepAtTrackEnd) {
      state.sleepAtTrackEnd = false;
      ctx.notify();
      await pausePlayback();
      return;
    }
    if (state.repeat == RepeatMode.one) {
      state.resumePosition = Duration.zero;
      await playCurrent();
      return;
    }
    final generation = state.playGeneration;
    final occurrence = state.queueIndex;
    final hasNoUpcoming = state.shuffle
        ? state.queue.length - state.shufflePlayed.length <= 0
        : state.queueIndex == state.queue.length - 1;
    if (hasNoUpcoming &&
        !engine.queueLocalContinuation() &&
        (state.personalDjActive || engine.canAutoRefill)) {
      await topUpQueue();
      if (!state.playIntent ||
          state.disposed ||
          generation != state.playGeneration ||
          occurrence != state.queueIndex) {
        return;
      }
    }
    await next(fromCompletion: true);
  }

  Future<void> next({bool fromCompletion = false}) async {
    state.autoAdvance = fromCompletion;
    if (state.localPlaybackBlocked) return;
    if (state.queue.isEmpty) return;
    final heard = state.loadedTrackId == currentTrack?.id;
    // Every manual advance is a skip signal with the fraction heard, even
    // mid-track. Skipping still consumes the track for this shuffle round.
    if (!fromCompletion && heard) {
      engine.recordDjSignal(DjSignal.skip);
    }
    state.playIntent = true;
    final pendingNext =
        state.playNextCount > 0 && state.playNextAnchorId == currentTrack?.id
        ? state.queueIndex + 1
        : null;
    if (state.shuffle && state.queue.length > 1) {
      state.shufflePlayed.add(state.queueIndex);
      List<int> unplayed() => [
        for (var i = 0; i < state.queue.length; i++)
          if (i != state.queueIndex && !state.shufflePlayed.contains(i)) i,
      ];
      var candidates = unplayed();
      if (candidates.isEmpty &&
          state.repeat != RepeatMode.all &&
          (state.personalDjActive || engine.canAutoRefill)) {
        // Autoplay: the DJ continues when the queue runs out.
        final generation = state.playGeneration;
        await dj.refillPersonalDjQueue(force: true);
        await engine.refillQueue();
        if (generation != state.playGeneration ||
            state.disposed ||
            !state.playIntent) {
          return;
        }
        candidates = unplayed();
      }
      if (candidates.isEmpty) {
        if (state.repeat != RepeatMode.all) {
          await endOfQueue();
          return;
        }
        // Exclude the previous song only for the first pick of the new round.
        state.shufflePlayed.clear();
        candidates = unplayed();
      }
      if (candidates.isEmpty) {
        await endOfQueue();
        return;
      }
      state.shuffleHistory.add(state.queueIndex);
      // "Play next" wins over the random pick.
      state.queueIndex = candidates.contains(pendingNext)
          ? pendingNext!
          : candidates[state.random.nextInt(candidates.length)];
      state.shufflePlayed.add(state.queueIndex);
    } else {
      int? nextIndex() => [
        for (var i = state.queueIndex + 1; i < state.queue.length; i++) i,
        if (state.repeat == RepeatMode.all)
          for (var i = 0; i <= state.queueIndex && i < state.queue.length; i++)
            i,
      ].firstOrNull;
      var target = nextIndex();
      if (target == null && state.personalDjActive) {
        // Autoplay: the DJ continues when the queue runs out.
        final generation = state.playGeneration;
        await dj.refillPersonalDjQueue(force: true);
        if (generation != state.playGeneration ||
            state.disposed ||
            !state.playIntent) {
          return;
        }
        target = nextIndex();
      }
      if (target == null && engine.canAutoRefill) {
        final generation = state.playGeneration;
        await engine.refillQueue();
        if (generation != state.playGeneration ||
            state.disposed ||
            !state.playIntent) {
          return;
        }
        target = nextIndex();
      }
      if (target == null) {
        await endOfQueue();
        return;
      }
      state.queueIndex = target;
    }
    if (state.queueIndex == pendingNext) {
      // Keep the remaining play-next items queued FIFO behind the new track.
      state.playNextAnchorId = state.queue[state.queueIndex].id;
      state.playNextCount--;
    }
    state.resumePosition = Duration.zero;
    await playCurrent();
  }

  Future<void> previous() async {
    if (state.localPlaybackBlocked) return;
    if (ctx.audio.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    if (state.queue.isEmpty) return;
    state.playIntent = true;
    if (state.shuffle && state.shuffleHistory.isNotEmpty) {
      state.queueIndex = state.shuffleHistory.removeLast();
      state.shufflePlayed.add(state.queueIndex);
    } else {
      state.queueIndex = state.queueIndex > 0 ? state.queueIndex - 1 : 0;
    }
    state.resumePosition = Duration.zero;
    await playCurrent();
  }

  bool get hasNextToAdvance => state.shuffle
      ? state.queue.length - state.shufflePlayed.length > 0
      : state.repeat == RepeatMode.all ||
            state.queueIndex < state.queue.length - 1;
}
