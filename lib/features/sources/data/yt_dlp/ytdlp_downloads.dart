import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/bridge/api/media.dart' as media;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_cache.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_native.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_process.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_progressive.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_urls.dart';

/// Explicit audio/video downloads and job cancellation.
class YtDlpDownloader {
  YtDlpDownloader({
    required YtDlpContext context,
    required YtDlpNativeGateway native,
    required YtDlpProcessRunner runner,
    required YtDlpAudioCache cache,
    required YtDlpProgressiveResolver progressive,
  }) : _context = context,
       _native = native,
       _runner = runner,
       _cache = cache,
       _progressive = progressive;

  final YtDlpContext _context;
  final YtDlpNativeGateway _native;
  final YtDlpProcessRunner _runner;
  final YtDlpAudioCache _cache;
  final YtDlpProgressiveResolver _progressive;

  // Download is 90 % of the progress; leaving the audio ready is the rest.
  static const _downloadShare = 0.9;

  // Keep the audio yt-dlp downloaded in `temp` ready. WebM Opus becomes Ogg
  // `.opus` without re-encoding (same quality as YouTube); M4A, Opus and MP3
  // are already usable. Nothing is re-encoded. The extensions match
  // `AppController._downloadExtensions`.
  static const _keepExtensions = {'.m4a', '.opus', '.mp3'};

  Future<File> download(
    Track track,
    File destination, {
    required String jobId,
    void Function(double)? onProgress,
  }) async {
    final target = YtDlpUrls.validateYouTube(track.pageUrl ?? '').toString();
    if (await destination.exists()) {
      throw StateError('El archivo de destino ya existe.');
    }
    await destination.parent.create(recursive: true);
    final temp = await Directory(
      destination.parent.path,
    ).createTemp('.aurora-');
    try {
      if (_context.cancelled.contains(jobId)) {
        throw StateError('Descarga cancelada.');
      }
      File file;
      if (_context.isAndroid) {
        if (onProgress != null) _context.progress[jobId] = onProgress;
        final legacy = _context.updateDirectory == null
            ? null
            : File(
                p.join(
                  _context.updateDirectory!.path,
                  'yt-dlp-audio',
                  '${YtDlpUrls.videoId(track)}.audio',
                ),
              );
        if (legacy != null &&
            await _cache.cachedDuration(
                  legacy,
                  expectedDuration: track.duration,
                ) !=
                null) {
          await _context.operation(
            () => _native.invoke('exportCachedAudio', {
              'path': legacy.path,
              'directory': temp.path,
              'jobId': jobId,
            }),
          );
        } else {
          await _native.native('download', {
            'target': target,
            'directory': temp.path,
            'jobId': jobId,
          });
        }
        // The Android native engine always delivers an MP3.
        file = File(p.join(temp.path, 'audio.mp3'));
      } else {
        // yt-dlp only downloads the best audio; Rust leaves it ready without
        // re-encoding.
        await _runner.run(
          [
            '--no-playlist',
            '-f',
            'bestaudio/best',
            '--newline',
            '--progress-template',
            'download:AURORA_PROGRESS:%(progress._percent_str)s',
            '-o',
            p.join(temp.path, 'audio.%(ext)s'),
            '--',
            target,
          ],
          jobId: jobId,
          onProgress: onProgress == null
              ? null
              : (value) => onProgress(value * _downloadShare),
        );
        file = await _finalizeAudio(temp, jobId, onProgress);
      }
      if (!await file.exists() || await file.length() == 0) {
        throw StateError('La descarga no produjo audio.');
      }
      final saved = File(
        p.setExtension(destination.path, p.extension(file.path).toLowerCase()),
      );
      if (await saved.exists()) throw StateError('El destino ya existe.');
      if (_context.cancelled.contains(jobId)) {
        throw StateError('Descarga cancelada.');
      }
      await file.rename(saved.path);
      onProgress?.call(1);
      return saved;
    } finally {
      _context.progress.remove(jobId);
      _context.cancelled.remove(jobId);
      if (await temp.exists()) await temp.delete(recursive: true);
    }
  }

  Future<File> _finalizeAudio(
    Directory temp,
    String jobId,
    void Function(double)? onProgress,
  ) async {
    _context.throwIfCancelled(jobId);
    final raw = <File>[];
    await for (final entry in temp.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = p.basename(entry.path);
      if (name.startsWith('audio.') &&
          !name.endsWith('.part') &&
          !name.endsWith('.ytdl') &&
          !name.endsWith('.json')) {
        raw.add(entry);
      }
    }
    if (raw.isEmpty) throw StateError('La descarga no produjo audio.');
    raw.sort((a, b) => b.lengthSync().compareTo(a.lengthSync()));
    final source = raw.first;
    final extension = p.extension(source.path).toLowerCase();
    if (_keepExtensions.contains(extension)) return source;
    if (extension != '.webm' && extension != '.mkv') {
      throw StateError('Formato de audio no admitido: $extension');
    }
    final target = File(p.join(temp.path, 'audio.opus'));
    final job = media.MediaJob.create();
    _context.mediaJobs[jobId] = job;
    final ticker = onProgress == null
        ? null
        : Timer.periodic(
            const Duration(milliseconds: 250),
            (_) => onProgress(
              _downloadShare + (1 - _downloadShare) * job.progress(),
            ),
          );
    try {
      final result = await job.remuxOpus(src: source.path, dst: target.path);
      if (_context.cancelled.contains(jobId)) {
        throw StateError('Descarga cancelada.');
      }
      if (!result.ok) {
        throw StateError('No se pudo guardar el audio: ${result.message}');
      }
      return target;
    } finally {
      ticker?.cancel();
      _context.mediaJobs.remove(jobId);
    }
  }

  /// Downloads a video container into [destination]'s parent directory. The
  /// destination basename is retained and the actual container extension is
  /// appended (for example, `abc.mp4` or `abc.webm`).
  Future<void> downloadVideo(
    Uri url,
    File destination, {
    required String jobId,
    void Function(double)? onProgress,
  }) async {
    final target = YtDlpUrls.validateVideoUrl(url.toString()).toString();
    await destination.parent.create(recursive: true);
    final parent = await destination.parent.resolveSymbolicLinks();
    final baseName = p.basenameWithoutExtension(destination.path);
    if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(baseName)) {
      throw ArgumentError('El nombre de destino no es válido.');
    }
    final temp = await Directory(parent).createTemp('.aurora-video-');
    try {
      if (_context.cancelled.contains(jobId)) {
        throw StateError('Descarga cancelada.');
      }
      if (_context.isAndroid) {
        if (onProgress != null) _context.progress[jobId] = onProgress;
        await _native.native('downloadVideo', {
          'target': target,
          'directory': temp.path,
          'jobId': jobId,
        });
      } else {
        await _runner.run(
          [
            '--no-playlist',
            '-f',
            'best[ext=mp4][vcodec!=none][acodec!=none]/best[vcodec!=none][acodec!=none]',
            '--max-filesize',
            '512M',
            '--newline',
            '--progress-template',
            'download:AURORA_PROGRESS:%(progress._percent_str)s',
            '-o',
            p.join(temp.path, 'video.%(ext)s'),
            '--',
            target,
          ],
          jobId: jobId,
          onProgress: onProgress,
        );
      }
      final outputs = await temp
          .list(followLinks: false)
          .where(
            (entry) =>
                entry is File &&
                RegExp(
                  r'^video\.(mp4|webm|mkv|mov|m4v|avi|flv|3gp|ogv)$',
                  caseSensitive: false,
                ).hasMatch(p.basename(entry.path)),
          )
          .cast<File>()
          .toList();
      if (outputs.length != 1 ||
          await outputs.single.length() == 0 ||
          await outputs.single.length() > YtDlpAudioCache.maxBytes) {
        throw StateError('La descarga no produjo un archivo de video válido.');
      }
      if (_context.cancelled.contains(jobId)) {
        throw StateError('Descarga cancelada.');
      }
      final finalFile = File(
        p.join(parent, '$baseName${p.extension(outputs.single.path)}'),
      );
      if (await FileSystemEntity.type(finalFile.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw StateError('El archivo de destino ya existe.');
      }
      await outputs.single.rename(finalFile.path);
      onProgress?.call(1);
    } finally {
      _context.progress.remove(jobId);
      _context.cancelled.remove(jobId);
      if (await temp.exists()) await temp.delete(recursive: true);
    }
  }

  Future<void> cancel(String jobId) async {
    if (jobId == 'resolve:${_context.progressiveVideoId}') {
      await _progressive.close();
    }
    if (_context.isAndroid) {
      if (jobId.startsWith('resolve:')) {
        _context.resolveCancellation++;
        final videoId = jobId.substring('resolve:'.length);
        final activeIds = (_context.resolveJobs[videoId] ?? const <String>{})
            .toList();
        _context.cancelled.addAll(activeIds);
        for (final activeId in activeIds) {
          await _native.cancelNative(activeId);
        }
      } else {
        _context.cancelled.add(jobId);
        await _native.cancelNative(jobId);
      }
      return;
    }
    if (jobId.startsWith('resolve:')) {
      final videoId = jobId.substring('resolve:'.length);
      for (final activeId
          in _context.resolveJobs[videoId] ?? const <String>{}) {
        if (_context.jobs[activeId] == null &&
            !_context.startingJobs.contains(activeId)) {
          continue;
        }
        _context.cancelled.add(activeId);
        _context.mediaJobs[activeId]?.cancel();
        final process = _context.jobs[activeId];
        if (process != null) await _runner.killTree(process);
      }
      return;
    }
    _context.cancelled.add(jobId);
    _context.mediaJobs[jobId]?.cancel();
    final process = _context.jobs[jobId];
    if (process != null) {
      await _runner.killTree(process);
    }
  }
}
