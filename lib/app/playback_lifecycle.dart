import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/features/playback/data/media_controls.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/reco_memory.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart'
    show jamCleanName;
import 'package:aurora_music/features/account/presentation/avatar_image.dart';
import 'package:aurora_music/features/account/data/library_snapshot_store.dart';
import 'package:aurora_music/features/playback/application/stream_orchestrator.dart'
    show AudioQuality;
import 'package:aurora_music/features/sources/domain/youtube_request_policy.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/playback_controller.dart';
import 'package:aurora_music/app/presence_coordinator.dart';
import 'package:aurora_music/app/session_store.dart';
import 'package:aurora_music/app/settings_coordinator.dart';

/// Startup, audio events, failure recovery and the system media session.
class PlaybackLifecycle {
  PlaybackLifecycle(
    this.ctx,
    this.library,
    this.store,
    this.presence,
    this.settings, {
    required this.playback,
    required this.canonicalDownloadRoot,
    required this.loadPlaylistPhotos,
    required this.listenScope,
  });

  final AppContext ctx;
  final LibraryStore library;
  final SessionStore store;
  final PresenceCoordinator presence;
  final SettingsCoordinator settings;
  final PlaybackController Function() playback;
  final Future<String> Function(String path) canonicalDownloadRoot;
  final void Function() loadPlaylistPhotos;
  final String Function() listenScope;

  AppState get state => ctx.state;

  MediaControls? controls;
  StreamSubscription<void>? _completedSubscription;
  StreamSubscription<String>? _nativeActions;

  Track? get currentTrack =>
      state.queueIndex >= 0 && state.queueIndex < state.queue.length
      ? state.queue[state.queueIndex]
      : null;

  Future<void> initialize({bool mediaControls = true}) async {
    state.ready = false;
    state.error = null;
    try {
      state.tracks = await ctx.database.readTracks();
      state.favoriteIds = await ctx.database.readFavorites();
      state.playlists = await ctx.database.readPlaylists();
      loadPlaylistPhotos();
      state.downloads = await ctx.database.readDownloads();
      final legacyRoot = Directory(
        p.join(ctx.supportDirectory.path, 'downloads'),
      );
      await legacyRoot.create(recursive: true);
      // Rewrite only what had no folder (one write per download on every start
      // made startup slow with large libraries).
      for (final job in state.downloads) {
        if (job.destinationRoot != null) continue;
        job.destinationRoot = await canonicalDownloadRoot(
          p.join(ctx.supportDirectory.path, 'downloads'),
        );
        await ctx.database.saveDownload(job);
      }
      state.recentTracks = library.lookup(await ctx.database.readHistory());
      state.djMode =
          DjMode.values.asNameMap()[ctx.preferences.getString('djMode')] ??
          DjMode.discover;
      state.djDiversity =
          (ctx.preferences.getDouble('djDiversity') ?? djDefaultDiversity)
              .clamp(0.0, djMaxDiversity);
      state.djArtistCooldown =
          ctx.preferences.getBool('djArtistCooldown') ?? true;
      final savedFilters = ctx.preferences.getString('djFilters');
      if (savedFilters != null) {
        try {
          state.djFilters = DjFilters.fromJson(
            jsonDecode(savedFilters) as Map<String, dynamic>,
          );
        } on FormatException {
          state.djFilters = const DjFilters();
        } on TypeError {
          state.djFilters = const DjFilters();
        }
      }
      state.djEvents = (ctx.preferences.getStringList('djEvents') ?? const [])
          .map(DjEvent.decode)
          .whereType<DjEvent>()
          .toList();
      final savedPalette = ctx.preferences.getString('accentPalette');
      state.accentPalette =
          savedPalette == 'automatic' ||
              AppPalette.accentColors.containsKey(savedPalette)
          ? savedPalette!
          : (ctx.preferences.getBool('adaptiveColors') == false
                ? 'terracotta'
                : 'automatic');
      state.adaptiveColors = state.accentPalette == 'automatic';
      state.accentColor =
          AppPalette.accentColors[state.accentPalette] ?? state.accentColor;
      state.reducedMotion = ctx.preferences.getBool('reducedMotion') ?? false;
      state.experimentalProgressivePlayback =
          ctx.source.supportsExperimentalProgressivePlayback &&
          (ctx.preferences.getBool('experimentalProgressivePlayback') ?? false);
      if (ctx.source.supportsExperimentalProgressivePlayback) {
        ctx.source.setExperimentalProgressivePlayback(
          state.experimentalProgressivePlayback,
        );
      }
      state.themeKind =
          const {
            'atelier',
            'modern',
            'brasa',
            'slush',
          }.contains(ctx.preferences.getString('themeKind'))
          ? ctx.preferences.getString('themeKind')!
          : 'modern';
      state.audioQuality =
          AudioQuality.values.asNameMap()[ctx.preferences.getString(
            'audioQuality',
          )] ??
          AudioQuality.high;
      settings.applyAudioQuality();
      ctx.discord.enabled = ctx.preferences.getBool('discordPresence') ?? true;
      state.themeMode = ThemeMode.values.firstWhere(
        (mode) => mode.name == ctx.preferences.getString('themeMode'),
        orElse: () => ThemeMode.dark,
      );
      state.profileName = jamCleanName(
        ctx.preferences.getString('profileName') ?? '',
        fallback: '',
      );
      try {
        final file = File(
          p.join(ctx.supportDirectory.path, 'profile_avatar.bin'),
        );
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty && bytes.length <= avatarMaxOutputBytes) {
            state.profileAvatar = bytes;
          }
        }
      } catch (_) {}
      ctx.eq.load();
      state.queue = library.lookup(
        ctx.preferences.getStringList('queue') ?? [],
      );
      state.queueIndex = state.queue.isEmpty
          ? -1
          : (ctx.preferences.getInt('queueIndex') ?? 0).clamp(
              0,
              state.queue.length - 1,
            );
      state.resumePosition = Duration(
        milliseconds: ctx.preferences.getInt('position') ?? 0,
      );
      state.repeat = RepeatMode.values.firstWhere(
        (mode) => mode.name == ctx.preferences.getString('repeat'),
        orElse: () => RepeatMode.off,
      );
      state.shuffle = ctx.preferences.getBool('shuffle') ?? false;
      state.autoRefill = ctx.preferences.getBool('autoRefill') ?? true;
      final directory = ctx.preferences.getString('toolDirectory');
      if (directory != null && (Platform.isWindows || Platform.isLinux)) {
        try {
          await ctx.source.configureToolDirectory(directory);
        } catch (_) {
          state.error =
              'La carpeta de herramientas cambió. Configúrala en Ajustes para usar YouTube.';
        }
      }
    } catch (exception) {
      ctx.report(exception);
    }
    // Library restoration must not prevent native playback initialization.
    try {
      if (!state.audioInitialized) {
        await ctx.audio.initialize();
        state.audioInitialized = true;
      }
      ctx.audio.setVolume(ctx.preferences.getDouble('volume') ?? 0.75);
      ctx.eq.apply();
      if (_completedSubscription == null) {
        ctx.audio.addListener(audioChanged);
        _completedSubscription = ctx.audio.completed.listen(
          (_) => unawaited(playback().onCompleted()),
        );
      }
      if (Platform.isAndroid) {
        _nativeActions ??= ctx.audio.mediaActions.listen((action) {
          if (state.jamPlaybackActive) return;
          final task = switch (action) {
            'next' => playback().next(),
            'previous' => playback().previous(),
            'play' => playback().resumePlayback(),
            'pause' => playback().pausePlayback(),
            'stop' => playback().stopPlayback(),
            _ => Future<void>.value(),
          };
          unawaited(task.catchError(ctx.report));
        });
      } else if (mediaControls && controls == null) {
        try {
          controls = MediaControls(
            audio: ctx.audio,
            onPlay: playback().resumePlayback,
            onPause: playback().pausePlayback,
            onStop: playback().stopPlayback,
            onNext: playback().next,
            onPrevious: playback().previous,
            onSeek: playback().seek,
          );
          await controls!.initialize();
          controls!.updateTrack(currentTrack);
        } catch (_) {
          state.error =
              'No se pudieron iniciar los controles multimedia del sistema. Puedes usar los controles de la app.';
        }
      }
      if (currentTrack != null) {
        unawaited(settings.updateAccent(currentTrack!));
      }
      await ctx.source.initializeUpdates(
        isPlaybackActive: () =>
            ctx.audio.isPlaying ||
            ctx.audio.isBuffering ||
            state.busy ||
            state.jamPlaybackActive,
        onStatusChanged: ctx.notify,
      );
    } catch (exception) {
      ctx.report(exception);
    } finally {
      state.ready = state.audioInitialized;
      ctx.notify();
    }
  }

  void audioChanged() {
    presence.updateDiscord();
    // Scrobble: never in a shared Jam (track null restarts the session).
    final loaded = currentTrack;
    if (!state.spotifyEnabled) {
      ctx.fmtracker?.observe(
        !state.jamPlaybackActive &&
                loaded != null &&
                state.loadedTrackId == loaded.id
            ? loaded
            : null,
        playing: ctx.audio.isPlaying,
        position: ctx.audio.position,
        duration: ctx.audio.duration,
      );
    }
    if (state.jamPlaybackActive) {
      ctx.notify();
      return;
    }
    final audioError = ctx.audio.lastError;
    final failure = YouTubeRequestPolicy.classify(audioError ?? '');
    if (audioError != null && audioError != state.error) {
      state.error = audioError;
    }
    if (state.playIntent &&
        !state.recovering &&
        ctx.audio.isPlaying &&
        ctx.audio.position - state.recoveryProgressPosition >=
            const Duration(seconds: 60)) {
      state.expiryRetries = 0;
      state.recoveryProgressPosition = ctx.audio.position;
    }
    if (ctx.audio.isPlaying &&
        ctx.audio.position >= AppState.openFailureWindow) {
      state.openFailureSkips = 0;
    }
    if (state.pendingPlay != null &&
        state.pendingPlay!.id == currentTrack?.id &&
        state.pendingPlayGeneration == state.playGeneration &&
        audioError == null &&
        ctx.audio.isPlaying &&
        ctx.audio.position >= AppState.openFailureWindow) {
      unawaited(confirmPlay());
    }
    if (audioError != null &&
        state.usingRemote &&
        state.recoverableRemoteTrackId == currentTrack?.id &&
        state.playIntent &&
        !state.recovering &&
        !state.busy &&
        state.expiryRetries < AppState.maxStreamRecoveryAttempts &&
        isRecoverableStreamError(audioError)) {
      unawaited(playback().recoverExpiredStream());
    } else if (audioError != null &&
        state.usingRemote &&
        state.recoverableRemoteTrackId == currentTrack?.id &&
        state.playIntent &&
        !state.recovering &&
        !state.busy &&
        ctx.audio.position < AppState.openFailureWindow &&
        isRecoverableStreamError(audioError)) {
      // Retries spent and the stream never really started: next track.
      skipUnopenableStream();
    } else if (audioError != null &&
        state.usingRemote &&
        (failure == YouTubeFailure.blocked ||
            (failure == YouTubeFailure.accessDenied &&
                !(currentTrack != null &&
                    ctx.source.isExpiredStream(currentTrack!))))) {
      ctx.source.reportPlaybackFailure(audioError);
    }
    maybePrefetchNext();
    if (ctx.audio.isPlaying &&
        DateTime.now().difference(state.lastSnapshot).inSeconds >= 5) {
      state.lastSnapshot = DateTime.now();
      unawaited(store.saveQueue().catchError((Object _) {}));
    }
    // Only the position changed: progress widgets listen to `audio`, the rest
    // of the tree does not need to rebuild five times per second.
    final sig = Object.hash(
      currentTrack?.id,
      ctx.audio.isPlaying,
      ctx.audio.isBuffering,
      ctx.audio.lastError,
      state.busy,
      state.usingRemote,
    );
    final now = DateTime.now();
    if (sig == state.audioSig &&
        now.difference(state.lastAudioNotify) < const Duration(seconds: 1)) {
      return;
    }
    state.audioSig = sig;
    state.lastAudioNotify = now;
    ctx.notify();
  }

  /// Writes history and memory for the loaded track once it really plays.
  Future<void> confirmPlay() async {
    final track = state.pendingPlay;
    final generation = state.pendingPlayGeneration;
    if (track == null) return;
    state.pendingPlay = null;
    try {
      final scope = listenScope();
      final device = cloudDeviceId(ctx.preferences);
      await ctx.database.recordListen(track, scope, device);
      if (generation != state.playGeneration || state.disposed) return;
      state.recentTracks = [
        track,
        ...state.recentTracks.where((item) => item.id != track.id),
      ].take(100).toList();
      // The engine anti-repeat memory counts what PLAYS.
      unawaited(
        RecsMemory.shared
            .record([track], DateTime.now())
            .then((_) {}, onError: (Object _) {}),
      );
      ctx.notify();
    } catch (exception) {
      ctx.report(exception);
    }
  }

  /// Moves on when a stream that never started failed past its retries, so a
  /// dead URL does not park the queue. Bounded to avoid a loop of failures.
  void skipUnopenableStream() {
    if (!state.playIntent ||
        state.openFailureSkips >= AppState.maxOpenFailureSkips ||
        !playback().hasNextToAdvance) {
      return;
    }
    state.openFailureSkips++;
    unawaited(playback().next(fromCompletion: true));
  }

  /// Warms the next queue item's URL once; shuffle and repeat-one skip it.
  void maybePrefetchNext() {
    final track = currentTrack;
    if (state.prefetching ||
        track == null ||
        !state.usingRemote ||
        !state.playIntent ||
        state.recovering ||
        !ctx.audio.isPlaying ||
        state.loadedTrackId != track.id ||
        state.shuffle ||
        state.repeat == RepeatMode.one) {
      return;
    }
    final duration = ctx.audio.duration;
    if (ctx.audio.position < const Duration(seconds: 10) &&
        !(duration > Duration.zero && ctx.audio.position * 2 >= duration)) {
      return;
    }
    final nextIndex = state.queueIndex + 1 < state.queue.length
        ? state.queueIndex + 1
        : state.repeat == RepeatMode.all && state.queue.length > 1
        ? 0
        : -1;
    if (nextIndex < 0) return;
    final upcoming = state.queue[nextIndex];
    final key = '${state.playGeneration}:${upcoming.id}';
    if (state.prefetchKey == key ||
        upcoming.id == track.id ||
        upcoming.isLocal ||
        upcoming.isPendingSpotifyMatch) {
      return;
    }
    state.prefetchKey = key;
    state.prefetching = true;
    final generation = state.playGeneration;
    unawaited(
      ctx.source.prefetch(upcoming).catchError((Object _) {}).whenComplete(() {
        // A queue change meanwhile only wastes the cached URL; allow a new one.
        state.prefetching = false;
        if (generation != state.playGeneration) state.prefetchKey = null;
      }),
    );
  }

  bool isRecoverableStreamError(String message) {
    final failure = YouTubeRequestPolicy.classify(message);
    if (failure == YouTubeFailure.blocked ||
        RegExp(r'\bblocked\b', caseSensitive: false).hasMatch(message)) {
      return false;
    }
    if (failure == YouTubeFailure.accessDenied) {
      return currentTrack != null && ctx.source.isExpiredStream(currentTrack!);
    }
    return RegExp(
      r'410|4xx\s+client\s+error|expired|termin[oó] antes de completar|premature\s+(?:eof|end)|timed?\s*out|timeout|socketexception|httpexception|connection\s+(?:reset|closed|aborted)|network_connection_(?:failed|timeout)|broken\s+pipe|unexpected\s+eof',
      caseSensitive: false,
    ).hasMatch(message);
  }

  void publishMetadata(Track track) {
    controls?.updateTrack(track);
    unawaited(ctx.audio.updateTrackMetadata(track).catchError((Object _) {}));
  }

  void updateControlsTrack(Track? track) => controls?.updateTrack(track);

  void clearControlsTrack() => controls?.updateTrack(null);

  Future<bool> activateControls() async =>
      controls == null ? true : controls!.activate();

  void cancelListeners() {
    unawaited(_nativeActions?.cancel());
    unawaited(_completedSubscription?.cancel());
    ctx.audio.removeListener(audioChanged);
  }

  void disposeControls() {
    if (controls != null) unawaited(controls!.dispose());
  }
}
