import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/bridge/api/media.dart' as media;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/data/progressive_audio_relay.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_cache.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_native.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_process.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_urls.dart';

/// Resolves audio through the experimental progressive WebM relay.
class YtDlpProgressiveResolver {
  YtDlpProgressiveResolver({
    required YtDlpContext context,
    required YtDlpNativeGateway native,
    required YtDlpProcessRunner runner,
    required YtDlpAudioCache cache,
  }) : _context = context,
       _native = native,
       _runner = runner,
       _cache = cache;

  final YtDlpContext _context;
  final YtDlpNativeGateway _native;
  final YtDlpProcessRunner _runner;
  final YtDlpAudioCache _cache;

  Future<void> close() async {
    final relay = _context.progressive;
    final download = _context.progressiveDownload;
    _context.progressive = null;
    _context.progressiveDownload = null;
    _context.progressiveVideoId = null;
    await relay?.dispose();
    await download?.then<void>(
      (_) {},
      onError: (Object _, StackTrace stack) {},
    );
  }

  Future<ResolvedAudio?> resolve(
    Track track,
    String target,
  ) => _context.operation(() async {
    final targetId = YtDlpUrls.targetVideoId(target);
    final videoId = track.id.startsWith('yt:')
        ? track.id.substring(3)
        : targetId ?? '';
    if (!YtDlpUrls.isValidVideoId(videoId) || targetId != videoId) {
      throw ArgumentError(
        'El identificador del video no coincide con el enlace.',
      );
    }
    final jobId =
        'progressive-$videoId-${DateTime.now().microsecondsSinceEpoch}';
    _context.resolveJobs.putIfAbsent(videoId, () => <String>{}).add(jobId);
    _context.startingJobs.add(jobId);
    var backgroundOwnsJob = false;
    try {
      final cache = await _cache.directory();
      final cached = File(
        p.join(await cache.resolveSymbolicLinks(), '$videoId.audio'),
      );
      final cachedDuration = await _cache.cachedDuration(
        cached,
        expectedDuration: track.duration,
      );
      _context.throwIfCancelled(jobId);
      if (cachedDuration != null) {
        await cached.setLastModified(DateTime.now());
        return ResolvedAudio(input: cached.path, duration: cachedDuration);
      }
      final cachedType = await FileSystemEntity.type(
        cached.path,
        followLinks: false,
      );
      if (cachedType != FileSystemEntityType.notFound) {
        if (cachedType != FileSystemEntityType.file) {
          throw StateError('El archivo de audio en cache no es seguro.');
        }
        await cached.delete();
      }
      const selection = 'bestaudio[ext=webm][protocol=https]/bestaudio/best';
      final raw = _context.isAndroid
          ? await _native.native('progressiveInfo', {
              'target': target,
              'jobId': jobId,
            })
          : await _runner.run([
              '--no-playlist',
              '-f',
              selection,
              '--dump-single-json',
              '--',
              target,
            ], jobId: jobId);
      _context.throwIfCancelled(jobId);
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final format = data['format_id']?.toString() ?? '';
      final seconds = (data['duration'] as num?)?.toDouble() ?? 0;
      // Moov-at-end MP4, fragmented DASH/HLS and unknown duration retain
      // the existing validated full-download path. yt-dlp owns every
      // remote request.
      if (data['ext'] != 'webm' ||
          data['protocol'] != 'https' ||
          !RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(format) ||
          !seconds.isFinite ||
          seconds <= 0) {
        return null;
      }
      final expected = Duration(milliseconds: (seconds * 1000).round());
      if (!YtDlpAudioCache.durationMatches(expected, track.duration)) {
        throw StateError('La duracion del audio no coincide con el video.');
      }
      final reportedSize = data['filesize'];
      final total =
          reportedSize is num &&
              reportedSize.isFinite &&
              reportedSize > 0 &&
              reportedSize == reportedSize.roundToDouble()
          ? reportedSize.toInt()
          : null;
      if (total != null && total > YtDlpAudioCache.maxBytes) {
        throw StateError('El audio supera el limite de 512 MiB.');
      }
      // Reserve disk space before growing the private input. Unknown-size
      // audio reserves the full cap; publication never duplicates the
      // staged file.
      await _cache.prune(
        cache,
        reserveBytes: total ?? YtDlpAudioCache.maxBytes,
      );
      _context.throwIfCancelled(jobId);
      final staging = await cache.createTemp('.aurora-progressive-$videoId-');
      final growing = File(p.join(staging.path, 'audio.webm'));
      ProgressiveAudioRelay? session;
      final completed = _context.operation(() async {
        try {
          _context.throwIfCancelled(jobId);
          if (_context.isAndroid) {
            await _native.native('progressiveAudio', {
              'target': target,
              'videoId': videoId,
              'directory': staging.path,
              'jobId': jobId,
              'formatId': format,
            });
          } else {
            await _runner.run([
              '--no-playlist',
              '-f',
              '$format[ext=webm][protocol=https]',
              '--no-part',
              '--no-continue',
              '--fixup',
              'never',
              '--max-filesize',
              '512M',
              '-o',
              growing.path,
              '--',
              target,
            ], jobId: jobId);
          }
          _context.throwIfCancelled(jobId);
          if (await FileSystemEntity.type(growing.path, followLinks: false) !=
              FileSystemEntityType.file) {
            throw StateError(
              'La descarga no produjo un archivo de audio seguro.',
            );
          }
          final length = await growing.length();
          if (length <= 0 ||
              length > YtDlpAudioCache.maxBytes ||
              (total != null && length != total)) {
            throw StateError('La descarga de audio esta incompleta.');
          }
          final duration = await _cache.audioDuration(growing);
          if (duration == null ||
              !YtDlpAudioCache.durationMatches(duration, expected) ||
              !YtDlpAudioCache.durationMatches(duration, track.duration)) {
            throw StateError(
              'La duracion del audio descargado no coincide con el video.',
            );
          }
          await _validateProgressiveDecode(growing, jobId);
          _context.throwIfCancelled(jobId);
          final relay = session;
          if (relay == null) {
            await growing.rename(cached.path);
          } else {
            await relay.publishTo(cached);
          }
          await _cache.prune(cache, protect: cached);
          return cached;
        } finally {
          if (await staging.exists()) await staging.delete(recursive: true);
          _finishResolveJob(videoId, jobId);
        }
      });
      backgroundOwnsJob = true;
      ProgressiveAudioRelay relay;
      try {
        relay = await ProgressiveAudioRelay.start(
          file: growing,
          completed: completed,
          expectedBytes: total,
          cancel: () => cancelJob(jobId),
        );
      } catch (_) {
        await cancelJob(jobId);
        await completed.catchError((Object _) => cached);
        rethrow;
      }
      _context.progressive = relay;
      _context.progressiveDownload = completed;
      session = relay;
      _context.progressiveVideoId = videoId;
      try {
        await relay.waitUntilReady();
        _context.throwIfCancelled(jobId);
        return ResolvedAudio(
          input: relay.uri.toString(),
          duration: expected,
          validateCompletion: () async {
            await relay.settled;
            if (!relay.isComplete) {
              throw StateError(
                'La descarga de audio fallo. Vuelve a intentar.',
              );
            }
          },
        );
      } catch (_) {
        await close();
        rethrow;
      }
    } finally {
      if (!backgroundOwnsJob) _finishResolveJob(videoId, jobId);
    }
  });

  void _finishResolveJob(String videoId, String jobId) {
    _context.startingJobs.remove(jobId);
    final jobs = _context.resolveJobs[videoId];
    jobs?.remove(jobId);
    if (jobs?.isEmpty ?? false) _context.resolveJobs.remove(videoId);
    _context.cancelled.remove(jobId);
  }

  Future<void> cancelJob(String jobId) async {
    if (!_context.startingJobs.contains(jobId)) return;
    _context.cancelled.add(jobId);
    if (_context.isAndroid) {
      await _native.cancelNative(jobId);
    } else {
      _context.mediaJobs[jobId]?.cancel();
      final process = _context.jobs[jobId];
      if (process != null) await _runner.killTree(process);
    }
  }

  Future<void> _validateProgressiveDecode(File file, String jobId) async {
    _context.throwIfCancelled(jobId);
    if (_context.audioDurationOverride != null) return;
    if (_context.isAndroid) {
      await _native.native('validateProgressiveAudio', {
        'path': file.path,
        'jobId': jobId,
      });
      return;
    }
    final job = media.MediaJob.create();
    _context.mediaJobs[jobId] = job;
    try {
      final result = await job
          .validate(path: file.path)
          .timeout(
            const Duration(minutes: 2),
            onTimeout: () {
              job.cancel();
              return const media.MediaResult(ok: false, message: 'tiempo');
            },
          );
      _context.throwIfCancelled(jobId);
      if (!result.ok) {
        throw StateError(
          'El audio descargado no se puede decodificar completamente.',
        );
      }
    } finally {
      _context.mediaJobs.remove(jobId);
    }
  }
}
