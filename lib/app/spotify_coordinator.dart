import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/queue/domain/queue_policy.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/import/application/spotify_link_import.dart';
import 'package:aurora_music/features/sources/application/spotify_metadata_provider.dart';
import 'package:aurora_music/features/sources/application/youtube_match.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/playback_controller.dart';
import 'package:aurora_music/app/queue_editing.dart';
import 'package:aurora_music/app/queue_engine.dart';
import 'package:aurora_music/app/session_store.dart';

/// Local imports and Spotify matching/import flows.
class SpotifyCoordinator {
  SpotifyCoordinator(
    this.ctx,
    this.library,
    this.store,
    this.engine,
    this.playback,
    this.queueEditing,
  );

  final AppContext ctx;
  final LibraryStore library;
  final SessionStore store;
  final QueueEngine engine;
  final PlaybackController playback;
  final QueueEditing queueEditing;

  AppState get state => ctx.state;

  Track? get currentTrack =>
      state.queueIndex >= 0 && state.queueIndex < state.queue.length
      ? state.queue[state.queueIndex]
      : null;

  Future<void> importFiles() async {
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'flac', 'ogg', 'opus', 'm4a', 'aac'],
      );
      if (selection.isEmpty) return;
      final directory = Directory(p.join(ctx.supportDirectory.path, 'imports'));
      await directory.create(recursive: true);
      for (final file in selection) {
        final path = file.path;
        if (path == null) continue;
        final id = 'local_${DateTime.now().microsecondsSinceEpoch}';
        final destination = p.join(
          directory.path,
          '$id${p.extension(path).toLowerCase()}',
        );
        await File(path).copy(destination);
        await library.remember(
          Track(
            id: id,
            title: p.basenameWithoutExtension(file.name),
            artist: 'Archivo local',
            localPath: destination,
          ),
        );
      }
      ctx.notify();
    } catch (exception) {
      ctx.report(exception);
    }
  }

  /// Brings a **public** Spotify playlist, album, artist or song from its link
  /// (without signing in). `null` on failure; the reason stays in
  /// [AppState.error].
  Future<SpotifyLinkImport?> fetchSpotifyLink(String text) async {
    try {
      return await (state.spotifyLinkImporter ??= SpotifyLinkImporter(
        catalog: SpotifyMetadataProvider(),
      )).import(text);
    } catch (exception) {
      ctx.report(exception);
      return null;
    }
  }

  Future<SpotifyImportResult?> pickSpotifyImport() async {
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json', 'csv'],
      );
      if (selection.isEmpty) return null;
      final file = selection.first;
      final path = file.path;
      if (path == null) {
        throw const FormatException(
          'No se pudo abrir el archivo seleccionado.',
        );
      }
      if (await File(path).length() > maxSpotifyImportBytes) {
        throw const FormatException('El archivo supera el límite de 20 MB.');
      }
      return SpotifyImportParser.parse(
        await File(path).readAsString(),
        extension: p.extension(file.name).replaceFirst('.', ''),
        fallbackPlaylistName: p.basenameWithoutExtension(file.name),
      );
    } catch (exception) {
      ctx.report(exception);
      return null;
    }
  }

  Future<bool> importSpotifyPlaylists(
    List<SpotifyImportPlaylist> imported,
  ) async {
    if (imported.isEmpty) return false;
    state.busy = true;
    ctx.notify();
    try {
      final stamp =
          '${DateTime.now().microsecondsSinceEpoch}_${state.random.nextInt(1 << 32)}';
      var trackNumber = 0;
      final newTracks = <Track>[];
      final newPlaylists = <MusicPlaylist>[];
      for (
        var playlistNumber = 0;
        playlistNumber < imported.length;
        playlistNumber++
      ) {
        final playlist = imported[playlistNumber];
        final trackIds = <String>[];
        for (final importedTrack in playlist.tracks) {
          final track = Track(
            id: 'spotify_${stamp}_${trackNumber++}',
            title: importedTrack.title,
            artist: importedTrack.artist,
            album: importedTrack.album,
            spotifyUri: importedTrack.uri,
            spotifyMatchPending: true,
          );
          newTracks.add(track);
          trackIds.add(track.id);
        }
        newPlaylists.add(
          MusicPlaylist(
            id: 'spotify_list_${stamp}_$playlistNumber',
            name: playlist.name,
            trackIds: trackIds,
          ),
        );
      }
      await ctx.database.saveTracksAndPlaylists(newTracks, newPlaylists);
      state.tracks.insertAll(0, newTracks);
      state.playlists.addAll(newPlaylists);
      state.error = null;
      unawaited(autoMatchSpotify());
      return true;
    } catch (exception) {
      ctx.report(exception);
      return false;
    } finally {
      state.busy = false;
      ctx.notify();
    }
  }

  /// Searches YouTube Music for the version of every imported Spotify track
  /// that is still pending and saves it when the match is reliable (title,
  /// artists and duration; see [YoutubeMatcher]). Doubtful ones stay pending
  /// for manual selection. It runs in the background after importing and when
  /// opening the app; it does nothing if already running or if there are no
  /// pending tracks.
  Future<void> autoMatchSpotify() async {
    if (state.spotifyMatchRun || state.disposed) return;
    final pending = [
      for (final t in state.tracks)
        if (t.isPendingSpotifyMatch) t,
    ];
    if (pending.isEmpty) return;
    state.spotifyMatchRun = true;
    state.spotifyMatching = true;
    state.spotifyMatchDone = 0;
    state.spotifyMatchTotal = pending.length;
    ctx.notify();
    final matcher = state.importMatcher ??= YoutubeMatcher(
      search: (q, k) => ctx.source.searchPage(q, k).then((p) => p.tracks),
      cacheKey: 'ytImportMatchCache',
    );
    var matched = 0, next = 0;
    Future<void> worker() async {
      while (next < pending.length && !state.disposed) {
        final track = pending[next++];
        try {
          final match = await matcher.match(track);
          if (match != null && !state.disposed) {
            if (await matchSpotifyTrack(track.id, match.track)) matched++;
          }
        } catch (_) {
          // No network or source failure: it stays pending for another time.
        }
        state.spotifyMatchDone++;
        ctx.notify();
      }
    }

    try {
      await Future.wait([for (var i = 0; i < 3; i++) worker()]);
    } finally {
      state.spotifyMatching = false;
      state.spotifyMatchRun = false;
      if (!state.disposed) {
        ctx.notify();
        state.onSpotifyMatchFinished?.call(matched, pending.length);
      }
    }
  }

  Future<List<Track>> findSpotifyMatches(Track track) async {
    return ctx.source.search('${track.title} ${track.artist}', limit: 3);
  }

  /// Spotify supplies descriptions only; the selected match supplies audio.
  /// Returns the track to save, or null (and warns) if the audio is invalid.
  Track? spotifyPlayable(Track metadata, Track match) {
    final uri = Uri.tryParse(match.pageUrl ?? '');
    final host = uri?.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    final hasAudioPage =
        uri?.scheme == 'https' &&
        const {'youtube.com', 'music.youtube.com', 'youtu.be'}.contains(host);
    if (match.isPendingSpotifyMatch || (!match.isLocal && !hasAudioPage)) {
      ctx.report(StateError('Selecciona una coincidencia de audio válida.'));
      return null;
    }
    return Track(
      id: match.id,
      title: metadata.title,
      artist: metadata.artist,
      duration: metadata.duration == Duration.zero
          ? match.duration
          : metadata.duration,
      artworkUrl: metadata.artworkUrl ?? match.artworkUrl,
      album: metadata.album ?? match.album,
      genres: metadata.genres.isEmpty ? match.genres : metadata.genres,
      spotifyUri: metadata.spotifyUri,
      pageUrl: match.pageUrl,
      localPath: match.localPath,
    );
  }

  /// [play] plays and rebuilds what comes next from this track
  /// ([playSpotifySeed]); otherwise it is appended or ([next]) inserted next.
  Future<bool> importSpotifyMetadataMatch(
    Track metadata,
    Track match, {
    bool play = false,
    bool next = false,
  }) async {
    if (play) return playSpotifySeed(metadata, match);
    final track = spotifyPlayable(metadata, match);
    if (track == null) return false;
    try {
      next
          ? await queueEditing.playNext(track)
          : await queueEditing.addToQueue(track);
      return true;
    } catch (exception) {
      ctx.report(exception);
      return false;
    }
  }

  /// Tap on a Spotify song, like Spotify radio: it plays now and what comes
  /// next is rebuilt from this track. History (and the track that was playing)
  /// and manually queued items are kept; suggested tracks and the rest of the
  /// previous context are replaced. [context] provides, in order, the rest of
  /// the matched album/playlist in batches; [extras] more songs from the
  /// artist. When the context runs out, radio (local engine + YouTube radio +
  /// [extras]) enters until [kQueueLookahead] ahead.
  Future<bool> playSpotifySeed(
    Track metadata,
    Track match, {
    Stream<List<(Track, Track)>>? context,
    Future<List<Track>> Function()? extras,
  }) async {
    if (state.jamPlaybackActive) return false;
    final playable = spotifyPlayable(metadata, match);
    if (playable == null) return false;
    try {
      await library.remember(playable);
    } catch (exception) {
      ctx.report(exception);
      return false;
    }
    final selected =
        state.tracks.where((item) => item.id == playable.id).firstOrNull ??
        playable;
    final generation = ++state.seedGeneration;
    final head = state.queueIndex >= 0 && state.queueIndex < state.queue.length
        ? state.queueIndex + 1
        : 0;
    final history = state.queue.take(head).toList();
    final ahead = state.queue.skip(head).toList();
    final keep = state.repeat == RepeatMode.one
        ? ahead
        : [
            for (final t in ahead)
              if (state.manualQueuedIds.contains(t.id)) t,
          ];
    keep.removeWhere((t) => recommendationTracksMatch(t, playable));
    state.playIntent = true;
    state.expiryRetries = 0;
    state.queue = [...history, selected, ...keep];
    state.queueIndex = history.length;
    state.autoAddedIds.removeWhere((id) => !keep.any((t) => t.id == id));
    state.playNextAnchorId = null;
    state.playNextCount = 0;
    state.shuffleHistory.clear();
    state.shufflePlayed
      ..clear()
      ..add(state.queueIndex);
    state.resumePosition = Duration.zero;
    final protectedIds = <String>{for (final t in keep) t.id};
    bool stale() => generation != state.seedGeneration || state.disposed;
    if (state.repeat != RepeatMode.one) {
      // Started before waiting for audio; refillQueue shares this future.
      state.refillFuture = rebuildAfterSeed(
        stale,
        protectedIds,
        context,
        extras,
      ).whenComplete(() => state.refillFuture = null);
    }
    await store.saveQueue();
    ctx.notify();
    await playback.playCurrent();
    return true;
  }

  Future<void> rebuildAfterSeed(
    bool Function() stale,
    Set<String> protectedIds,
    Stream<List<(Track, Track)>>? context,
    Future<List<Track>> Function()? extras,
  ) async {
    // First index after the protected ones (manually queued + context added).
    int tailStart() {
      var i = state.queueIndex + 1;
      while (i < state.queue.length &&
          protectedIds.contains(state.queue[i].id)) {
        i++;
      }
      return i;
    }

    try {
      if (context != null) {
        await for (final chunk in context) {
          if (stale()) return;
          final fresh = <Track>[];
          for (final (spotify, yt) in chunk) {
            final t = spotifyPlayable(spotify, yt);
            if (t != null &&
                !state.queue.any((q) => recommendationTracksMatch(q, t)) &&
                !fresh.any((q) => recommendationTracksMatch(q, t))) {
              fresh.add(t);
            }
          }
          if (fresh.isEmpty) continue;
          for (final t in fresh) {
            await library.remember(t);
          }
          if (stale()) return;
          state.queue.insertAll(tailStart(), fresh);
          protectedIds.addAll(fresh.map((t) => t.id));
          await store.saveQueue();
          ctx.notify();
        }
      }
      if (stale()) return;
      if (state.queue.length - state.queueIndex - 1 >= kQueueLookahead) return;
      await engine.fillQueue(
        target: kQueueLookahead,
        allowed: () => !stale() && !state.jamPlaybackActive,
        priority: extras == null
            ? null
            : () => extras().timeout(const Duration(seconds: 8)),
        // With "Fill the queue" off only what the seed offers enters.
        fallbacks: engine.canAutoRefill,
        insertAt: tailStart,
      );
    } catch (_) {
      // The safety net (refillQueue) covers whatever is missing.
    }
  }

  Future<bool> matchSpotifyTrack(
    String trackId,
    Track match, {
    bool play = false,
  }) async {
    final index = state.tracks.indexWhere((track) => track.id == trackId);
    if (index < 0 || !state.tracks[index].isPendingSpotifyMatch) return false;
    final localMatch = match.isLocal && File(match.localPath!).existsSync();
    if (!localMatch && (match.pageUrl == null || match.pageUrl!.isEmpty)) {
      ctx.report(
        StateError('El resultado no incluye un enlace de YouTube válido.'),
      );
      return false;
    }
    final original = state.tracks[index];
    final updated = original.copyWith(
      pageUrl: match.pageUrl,
      artworkUrl: match.artworkUrl,
      duration: match.duration,
      spotifyMatchPending: false,
      localPath: localMatch ? match.localPath : null,
    );
    try {
      await ctx.database.saveTrack(updated);
      state.tracks[index] = updated;
      for (var i = 0; i < state.queue.length; i++) {
        if (state.queue[i].id == trackId) state.queue[i] = updated;
      }
      state.error = null;
      ctx.notify();
      if (play) {
        final queuePosition = state.queue.indexWhere(
          (track) => track.id == trackId,
        );
        if (queuePosition >= 0) {
          await playback.playQueueAt(queuePosition);
        } else {
          await playback.playTrack(updated);
        }
      }
      return true;
    } catch (exception) {
      ctx.report(exception);
      return false;
    }
  }

  Future<void> importPlaylist(String url) async {
    state.busy = true;
    ctx.notify();
    try {
      final imported = await ctx.source.importPlaylist(Uri.parse(url.trim()));
      for (final track in imported) {
        await library.remember(track);
      }
      final playlist = MusicPlaylist(
        id: 'list_${DateTime.now().microsecondsSinceEpoch}',
        name: 'Lista importada',
        trackIds: imported.map((item) => item.id).toList(),
      );
      await ctx.database.savePlaylist(playlist);
      state.playlists.add(playlist);
    } catch (exception) {
      ctx.report(exception);
    } finally {
      state.busy = false;
      ctx.notify();
    }
  }
}
