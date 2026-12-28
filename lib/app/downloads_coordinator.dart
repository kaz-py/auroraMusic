import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/playback_lifecycle.dart';

/// Download queue, worker and destination folder management.
class DownloadsCoordinator {
  DownloadsCoordinator(
    this.ctx,
    this.library,
    this.lifecycle,
    this.resolveSpotify,
  );

  final Future<Track?> Function(Track) resolveSpotify;

  final AppContext ctx;
  final LibraryStore library;
  final PlaybackLifecycle lifecycle;

  AppState get state => ctx.state;

  bool get canConfigureDownloadDirectory =>
      Platform.isWindows || Platform.isLinux;

  String get downloadsDirectoryPath =>
      ctx.preferences.getString('downloadsDirectory') ??
      p.join(ctx.supportDirectory.path, 'downloads');

  Track? get currentTrack =>
      state.queueIndex >= 0 && state.queueIndex < state.queue.length
      ? state.queue[state.queueIndex]
      : null;

  // Formats a download may leave: Opus and M4A as the source serves them, and
  // MP3 (Android and older downloads).
  static const _downloadExtensions = ['.opus', '.m4a', '.mp3'];

  bool canDownloadTrack(Track track) =>
      !track.isLocal &&
      !track.isPendingSpotifyMatch &&
      (track.pageUrl != null || library.needsSharedMatch(track));

  Future<void> downloadTrack(Track track) async {
    if (track.isLocal && File(track.localPath!).existsSync()) return;
    if (!canDownloadTrack(track)) {
      ctx.report(StateError('Esta canción no tiene una fuente descargable.'));
      return;
    }
    await _enqueue([track]);
  }

  Future<void> downloadPlaylist(String id, List<Track> tracks) =>
      _enqueue(tracks, playlistId: id);

  Future<void> _enqueue(List<Track> tracks, {String? playlistId}) async {
    final root = downloadsDirectoryPath;
    try {
      if (root == p.join(ctx.supportDirectory.path, 'downloads')) {
        await Directory(root).create(recursive: true);
      }
      final destinationRoot = await canonicalDownloadRoot(root);
      if (state.disposed) return;
      if (playlistId == null) {
        final track = tracks.single;
        if (state.downloads.any(
          (j) =>
              j.track.id == track.id &&
              (j.isActive || j.status == DownloadStatus.completed),
        )) {
          return;
        }
        await library.remember(track);
      }
      if (state.disposed) return;
      final seen = <String>{};
      final failed = <String, DownloadJob>{};
      for (final job in state.downloads) {
        if (job.isActive || job.status == DownloadStatus.completed) {
          seen.add(job.track.id);
        } else if (job.status == DownloadStatus.failed &&
            job.playlistId == playlistId) {
          failed[job.track.id] = job;
        }
      }
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final jobs = <DownloadJob>[];
      for (final track in tracks) {
        if (track.isLocal || !seen.add(track.id)) continue;
        final retry = failed[track.id];
        if (retry != null) state.downloads.remove(retry);
        jobs.add(
          DownloadJob(
            id: retry?.id ?? 'job_${stamp}_${jobs.length}',
            playlistId: playlistId,
            track: track,
            destinationRoot: destinationRoot,
          ),
        );
      }
      if (jobs.isEmpty) return;
      state.downloads.insertAll(0, jobs.reversed);
      for (final job in jobs) {
        if (state.disposed) return;
        try {
          await ctx.database.saveDownload(job);
        } catch (exception) {
          job.status = DownloadStatus.failed;
          job.error = exception.toString();
          ctx.report(exception);
        }
      }
      ctx.notify();
      if (!state.processingDownloads) {
        state.downloadWorker = processDownloads();
        unawaited(state.downloadWorker);
      }
    } catch (exception) {
      ctx.report(exception);
    }
  }

  Future<void> processDownloads() async {
    if (state.processingDownloads || state.disposed) return;
    state.processingDownloads = true;
    try {
      while (!state.disposed) {
        final waiting = state.downloads.where(
          (job) => job.status == DownloadStatus.queued,
        );
        if (waiting.isEmpty) break;
        final job = waiting.last;
        job.status = DownloadStatus.downloading;
        await ctx.database.saveDownload(job);
        if (state.disposed) return;
        if (job.status == DownloadStatus.cancelled) continue;
        ctx.notify();
        try {
          if (job.track.isPendingSpotifyMatch ||
              library.needsSharedMatch(job.track)) {
            final resolved = await resolveSpotify(job.track);
            if (state.disposed) return;
            if (!job.isActive) continue;
            if (resolved == null ||
                resolved.isPendingSpotifyMatch ||
                resolved.pageUrl == null) {
              throw StateError('Elige una coincidencia de audio y reintenta.');
            }
            job.track = resolved;
          }
          if (!canDownloadTrack(job.track)) {
            throw StateError('Esta canción no tiene una fuente descargable.');
          }
          final directory = Directory(job.destinationRoot!);
          await directory.create(recursive: true);
          if (state.disposed) return;
          final safeId = safeDownloadId(job.track.id);
          // The source chooses the extension (Opus/M4A without re-encoding on
          // desktop, MP3 on Android); `.mp3` is only the suggestion.
          final destination = File(p.join(directory.path, '$safeId.mp3'));
          for (final extension in _downloadExtensions) {
            final existing = File(p.join(directory.path, '$safeId$extension'));
            if (await existing.exists()) {
              throw FileSystemException(
                'El archivo de destino ya existe.',
                existing.path,
              );
            }
          }
          if (state.disposed) return;
          if (!job.isActive) continue;
          final saved = await ctx.source.download(
            job.track,
            destination,
            jobId: job.id,
            onProgress: (progress) {
              if (job.status != DownloadStatus.downloading) return;
              job.progress = progress.clamp(0, 1);
              ctx.notify();
            },
          );
          if (state.disposed) return;
          if (job.status != DownloadStatus.cancelled) {
            job.status = DownloadStatus.completed;
            job.progress = 1;
            job.localPath = saved.path;
            final downloaded = job.track.copyWith(localPath: saved.path);
            await library.remember(downloaded);
            state.queue = state.queue
                .map((item) => item.id == downloaded.id ? downloaded : item)
                .toList();
            state.searchResults = state.searchResults
                .map((item) => item.id == downloaded.id ? downloaded : item)
                .toList();
            state.recentTracks = state.recentTracks
                .map((item) => item.id == downloaded.id ? downloaded : item)
                .toList();
          } else if (await saved.exists()) {
            final root = await directory.resolveSymbolicLinks();
            final target = await saved.resolveSymbolicLinks();
            if (p.dirname(target) == root &&
                isDownloadName(p.basename(target), job.track.id)) {
              await File(target).delete();
            }
          }
        } catch (exception) {
          if (state.disposed) return;
          if (job.status != DownloadStatus.cancelled) {
            job.status = DownloadStatus.failed;
            job.error = exception.toString();
          }
        }
        if (state.disposed) return;
        await ctx.database.saveDownload(job);
        ctx.notify();
      }
    } finally {
      state.processingDownloads = false;
    }
  }

  Future<void> cancelPlaylistDownload(String id) async {
    await Future.wait([
      for (final job in state.downloads)
        if (job.playlistId == id && job.isActive) cancelDownload(job),
    ]);
  }

  Future<void> cancelDownload(DownloadJob job) async {
    if (!job.isActive) return;
    final running = job.status == DownloadStatus.downloading;
    job.status = DownloadStatus.cancelled;
    try {
      if (running) await ctx.source.cancel(job.id);
    } catch (exception) {
      ctx.report(exception);
    } finally {
      if (!state.disposed) {
        await ctx.database.saveDownload(job);
        ctx.notify();
      }
    }
  }

  Future<void> retryDownload(DownloadJob job) async {
    if (job.status != DownloadStatus.failed &&
        job.status != DownloadStatus.cancelled) {
      return;
    }
    final playlistId = job.playlistId;
    if (playlistId == null) {
      await downloadTrack(job.track);
    } else {
      await downloadPlaylist(playlistId, [job.track]);
    }
  }

  Future<void> removeDownload(DownloadJob job) async {
    if (job.status != DownloadStatus.completed) return;
    try {
      final localPath = job.localPath;
      if (localPath != null && await File(localPath).exists()) {
        final root = await canonicalDownloadRoot(
          job.destinationRoot ?? p.join(ctx.supportDirectory.path, 'downloads'),
        );
        final file = File(localPath);
        final absolutePath = p.normalize(p.absolute(file.path));
        final canonicalParent = await Directory(
          p.dirname(absolutePath),
        ).resolveSymbolicLinks();
        final target = await file.resolveSymbolicLinks();
        if (!p.equals(canonicalParent, root) ||
            !isDownloadName(p.basename(absolutePath), job.track.id) ||
            !p.equals(p.dirname(target), root) ||
            !isDownloadName(p.basename(target), job.track.id)) {
          throw StateError('La descarga está fuera de la carpeta de Aurora.');
        }
        if (currentTrack?.id == job.track.id && !state.usingRemote) {
          state.resumePosition = ctx.audio.position;
          ++state.playGeneration;
          await ctx.audio.stop();
          state.loadedTrackId = null;
          lifecycle.clearControlsTrack();
        }
        await File(target).delete();
      }
      final remembered = state.tracks
          .where((track) => track.id == job.track.id)
          .firstOrNull;
      if (remembered != null) {
        final updated = remembered.copyWith(clearLocalPath: true);
        state.tracks = state.tracks
            .map((track) => track.id == updated.id ? updated : track)
            .toList();
        state.queue = state.queue
            .map((track) => track.id == updated.id ? updated : track)
            .toList();
        state.searchResults = state.searchResults
            .map((track) => track.id == updated.id ? updated : track)
            .toList();
        state.recentTracks = state.recentTracks
            .map((track) => track.id == updated.id ? updated : track)
            .toList();
        await ctx.database.saveTrack(updated);
      }
      await ctx.database.deleteDownload(job.id);
      state.downloads.removeWhere((item) => item.id == job.id);
      ctx.notify();
    } catch (exception) {
      ctx.report(exception);
    }
  }

  Future<String> canonicalDownloadRoot(String path) async {
    final directory = Directory(path);
    if (!await directory.exists()) throw ArgumentError('La carpeta no existe.');
    final root = await directory.resolveSymbolicLinks();
    final probe = File(
      p.join(root, '.aurora-write-${DateTime.now().microsecondsSinceEpoch}'),
    );
    try {
      await probe.writeAsBytes(const []);
    } finally {
      if (await probe.exists()) await probe.delete();
    }
    return p.normalize(root);
  }

  bool isDownloadName(String name, String trackId) =>
      _downloadExtensions.contains(p.extension(name).toLowerCase()) &&
      p.basenameWithoutExtension(name) == safeDownloadId(trackId);

  String safeDownloadId(String id) =>
      id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<void> configureDownloadDirectory(String? path) async {
    if (!canConfigureDownloadDirectory) {
      state.error =
          'La carpeta de descargas no se puede configurar en Android.';
      ctx.notify();
      return;
    }
    if (state.downloads.any(
      (job) =>
          job.status == DownloadStatus.queued ||
          job.status == DownloadStatus.downloading,
    )) {
      ctx.report(
        StateError(
          'Espera a que terminen las descargas antes de cambiar la carpeta.',
        ),
      );
      return;
    }
    try {
      final selected = path ?? p.join(ctx.supportDirectory.path, 'downloads');
      if (path == null) await Directory(selected).create(recursive: true);
      final root = await canonicalDownloadRoot(selected);
      await ctx.preferences.setString('downloadsDirectory', root);
      state.error = null;
    } catch (exception) {
      ctx.report(exception);
    }
    ctx.notify();
  }

  Future<void> chooseDownloadDirectory() async {
    if (!canConfigureDownloadDirectory) return configureDownloadDirectory('');
    if (state.configuringDownloadDirectory) return;
    state.configuringDownloadDirectory = true;
    ctx.notify();
    try {
      final selected = await FilePicker.getDirectoryPath();
      if (selected != null) await configureDownloadDirectory(selected);
    } catch (exception) {
      ctx.report(exception);
    } finally {
      state.configuringDownloadDirectory = false;
      ctx.notify();
    }
  }

  Future<void> openDownloadDirectory() async {
    if (!canConfigureDownloadDirectory) {
      ctx.report(
        UnsupportedError(
          'Abrir la carpeta de descargas no está disponible en Android.',
        ),
      );
      return;
    }
    try {
      final root = p.normalize(p.absolute(downloadsDirectoryPath));
      await Directory(root).create(recursive: true);
      await Process.start(
        Platform.isWindows ? 'explorer.exe' : 'xdg-open',
        [root],
        mode: ProcessStartMode.detached,
      );
    } catch (exception) {
      ctx.report(exception);
    }
  }
}
