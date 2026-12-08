import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_cache.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_native.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_process.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_progressive.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_tools.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_urls.dart';

/// Resolves a track to playable audio on desktop and Android.
class YtDlpResolver {
  YtDlpResolver({
    required YtDlpContext context,
    required YtDlpNativeGateway native,
    required YtDlpProcessRunner runner,
    required YtDlpAudioCache cache,
    required YtDlpProgressiveResolver progressive,
    required YtDlpToolManager tools,
  }) : _context = context,
       _native = native,
       _runner = runner,
       _cache = cache,
       _progressive = progressive,
       _tools = tools;

  final YtDlpContext _context;
  final YtDlpNativeGateway _native;
  final YtDlpProcessRunner _runner;
  final YtDlpAudioCache _cache;
  final YtDlpProgressiveResolver _progressive;
  final YtDlpToolManager _tools;

  Future<ResolvedAudio> resolve(Track track) async {
    final cancellation = _context.resolveCancellation;
    final progressiveEnabled = _context.experimentalProgressive;
    await _progressive.close();
    if (_context.isAndroid && cancellation != _context.resolveCancellation) {
      throw StateError('Resolución cancelada.');
    }
    if (track.isLocal && await File(track.localPath!).exists()) {
      return ResolvedAudio(input: track.localPath!, duration: track.duration);
    }
    if (track.isLocal && track.pageUrl == null) {
      throw StateError(
        'El archivo local ya no está disponible. Impórtalo nuevamente.',
      );
    }
    final target = YtDlpUrls.validateYouTube(track.pageUrl ?? '').toString();
    if (progressiveEnabled &&
        _context.supportsExperimentalProgressivePlayback) {
      final result = await _progressive.resolve(track, target);
      if (result != null) return result;
    }
    if (YtDlpToolManager.isDesktop && !_context.isAndroid) {
      return _resolveWindowsAudio(track, target);
    }
    if (_context.isAndroid) return _resolveAndroidAudio(track, target);
    final raw = Platform.isAndroid
        ? await _native.native('resolve', {'target': target})
        : await _runner.run([
            '--no-playlist',
            '-f',
            'bestaudio/best',
            '--dump-single-json',
            '--',
            target,
          ]);
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final url = data['url'] as String?;
    if (url == null || Uri.tryParse(url)?.scheme != 'https') {
      throw StateError('No hay audio disponible.');
    }
    return ResolvedAudio(
      input: url,
      headers: (data['http_headers'] as Map? ?? {}).map(
        (k, v) => MapEntry(k.toString(), v.toString()),
      ),
      duration: Duration(
        milliseconds: ((data['duration'] as num? ?? 0) * 1000).round(),
      ),
    );
  }

  Future<ResolvedAudio> _resolveWindowsAudio(
    Track track,
    String target,
  ) => _context.operation(() async {
    final targetId = YtDlpUrls.targetVideoId(target);
    final videoId = track.id.startsWith('yt:')
        ? track.id.substring(3)
        : targetId ?? '';
    if (!YtDlpUrls.isValidVideoId(videoId)) {
      throw ArgumentError('El identificador del video no es v\u00e1lido.');
    }
    if (track.id.startsWith('yt:') && targetId != videoId) {
      throw ArgumentError(
        'El identificador del video no coincide con el enlace.',
      );
    }

    final jobId = 'resolve-$videoId-${DateTime.now().microsecondsSinceEpoch}';
    _context.resolveJobs.putIfAbsent(videoId, () => <String>{}).add(jobId);
    _context.startingJobs.add(jobId);
    try {
      if (_tools.toolDirectory == null) {
        throw StateError(
          'Selecciona la carpeta de yt-dlp, FFmpeg y Deno en Ajustes.',
        );
      }
      final cache = await _cache.directory();
      final cachePath = await cache.resolveSymbolicLinks();

      final cached = File(p.join(cachePath, '$videoId.audio'));
      final cachedDuration = await _cache.cachedDuration(
        cached,
        expectedDuration: track.duration,
      );
      _context.throwIfCancelled(jobId);
      if (cachedDuration != null) {
        await cached.setLastModified(DateTime.now());
        await _cache.prune(cache, protect: cached);
        _context.throwIfCancelled(jobId);
        return ResolvedAudio(input: cached.path, duration: cachedDuration);
      }
      final cachedType = await FileSystemEntity.type(
        cached.path,
        followLinks: false,
      );
      if (cachedType != FileSystemEntityType.notFound) {
        if (cachedType != FileSystemEntityType.file) {
          throw StateError('El archivo de audio en cach\u00e9 no es seguro.');
        }
        await cached.delete();
      }

      await _cache.prune(cache);
      final staging = await cache.createTemp('.aurora-yt-$videoId-');
      try {
        await _runner.run([
          '--no-playlist',
          '-f',
          'bestaudio/best',
          '--max-filesize',
          '${YtDlpAudioCache.maxBytes ~/ (1024 * 1024)}M',
          '--newline',
          '--progress-template',
          'download:AURORA_PROGRESS:%(progress._percent_str)s',
          '-o',
          p.join(staging.path, 'audio.%(ext)s'),
          '--',
          target,
        ], jobId: jobId);
        final outputs = await staging
            .list(followLinks: false)
            .where(
              (entity) =>
                  entity is File &&
                  RegExp(
                    r'^audio\.[A-Za-z0-9]{1,8}$',
                  ).hasMatch(p.basename(entity.path)),
            )
            .toList();
        if (outputs.length != 1 || outputs.single is! File) {
          throw StateError(
            'La descarga no produjo un \u00fanico archivo de audio.',
          );
        }
        final downloaded = outputs.single as File;
        final length = await downloaded.length();
        final duration = length <= YtDlpAudioCache.maxBytes
            ? await _cache.audioDuration(downloaded)
            : null;
        if (length == 0 || duration == null) {
          throw StateError(
            'La descarga de audio est\u00e1 incompleta o no es v\u00e1lida.',
          );
        }
        _context.throwIfCancelled(jobId);
        if (!YtDlpAudioCache.durationMatches(duration, track.duration)) {
          throw StateError(
            'La duraci\u00f3n del audio descargado no coincide con el video.',
          );
        }
        if (await cached.exists()) {
          final existingDuration = await _cache.cachedDuration(
            cached,
            expectedDuration: track.duration,
          );
          _context.throwIfCancelled(jobId);
          if (existingDuration != null) {
            await cached.setLastModified(DateTime.now());
            _context.throwIfCancelled(jobId);
            await _cache.prune(cache, protect: cached);
            _context.throwIfCancelled(jobId);
            return ResolvedAudio(
              input: cached.path,
              duration: existingDuration,
            );
          }
          final type = await FileSystemEntity.type(
            cached.path,
            followLinks: false,
          );
          if (type == FileSystemEntityType.file) await cached.delete();
          if (type != FileSystemEntityType.notFound &&
              type != FileSystemEntityType.file) {
            throw StateError('El archivo de audio en cach\u00e9 no es seguro.');
          }
        }
        _context.throwIfCancelled(jobId);
        try {
          await downloaded.rename(cached.path);
        } on FileSystemException {
          final existingDuration = await _cache.cachedDuration(
            cached,
            expectedDuration: track.duration,
          );
          _context.throwIfCancelled(jobId);
          if (existingDuration == null) rethrow;
          await cached.setLastModified(DateTime.now());
          await _cache.prune(cache, protect: cached);
          _context.throwIfCancelled(jobId);
          return ResolvedAudio(input: cached.path, duration: existingDuration);
        }
        _context.throwIfCancelled(jobId);
        await _cache.prune(cache, protect: cached);
        _context.throwIfCancelled(jobId);
        return ResolvedAudio(input: cached.path, duration: duration);
      } finally {
        if (await staging.exists()) await staging.delete(recursive: true);
      }
    } finally {
      _context.startingJobs.remove(jobId);
      final jobs = _context.resolveJobs[videoId];
      jobs?.remove(jobId);
      if (jobs?.isEmpty ?? false) _context.resolveJobs.remove(videoId);
      _context.cancelled.remove(jobId);
    }
  });

  /// One yt-dlp extraction of a streamable HTTPS URL; never downloads audio.
  Future<ResolvedAudio> resolveStreamUrl(Track track) => _resolveAndroidAudio(
    track,
    YtDlpUrls.validateYouTube(track.pageUrl ?? '').toString(),
  );

  Future<ResolvedAudio> _resolveAndroidAudio(Track track, String target) {
    final targetId = YtDlpUrls.targetVideoId(target);
    final videoId = track.id.startsWith('yt:')
        ? track.id.substring(3)
        : targetId ?? '';
    if (!YtDlpUrls.isValidVideoId(videoId) || targetId != videoId) {
      throw ArgumentError(
        'El identificador del video no coincide con el enlace.',
      );
    }
    final cached = _context.streamCache[videoId];
    if (cached != null &&
        _context
            .now()
            .add(const Duration(minutes: 2))
            .isBefore(cached.expires)) {
      return Future.value(cached.audio);
    }
    return _context.streamRequests.putIfAbsent(videoId, () {
      final future = _fetchAndroidStream(track, target, videoId);
      return future.whenComplete(() {
        _context.streamRequests.remove(videoId);
      });
    });
  }

  Future<ResolvedAudio> _fetchAndroidStream(
    Track track,
    String target,
    String videoId,
  ) async {
    final jobId = 'resolve-$videoId-${_context.now().microsecondsSinceEpoch}';
    _context.resolveJobs.putIfAbsent(videoId, () => <String>{}).add(jobId);
    _context.startingJobs.add(jobId);
    try {
      final raw = _context.isAndroid
          ? await _native.native('resolve', {'target': target, 'jobId': jobId})
          : await _runner.run([
              '--no-playlist',
              '-f',
              'bestaudio',
              '--dump-single-json',
              '--',
              target,
            ]);
      _context.throwIfCancelled(jobId);
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final input = data['url'] as String?;
      final uri = input == null ? null : Uri.tryParse(input);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw StateError('No hay una URL HTTPS reproducible disponible.');
      }
      final headers = <String, String>{};
      for (final entry in (data['http_headers'] as Map? ?? {}).entries) {
        final name = entry.key.toString(), value = entry.value.toString();
        if (!RegExp(r'^[A-Za-z0-9-]+$').hasMatch(name) ||
            value.contains('\r') ||
            value.contains('\n')) {
          throw StateError('La fuente devolvió cabeceras de audio inválidas.');
        }
        // Credentials stay in the resolver; only ordinary stream headers cross.
        if (const {
          'cookie',
          'authorization',
          'proxy-authorization',
        }.contains(name.toLowerCase())) {
          continue;
        }
        headers[name] = value;
      }
      final duration = (data['duration'] as num?)?.toDouble();
      final audio = ResolvedAudio(
        input: input!,
        headers: headers,
        duration: duration != null && duration.isFinite && duration > 0
            ? Duration(milliseconds: (duration * 1000).round())
            : track.duration,
      );
      final expirySeconds = int.tryParse(
        uri.queryParameters['expire'] ?? uri.queryParameters['expires'] ?? '',
      );
      final expires = expirySeconds == null
          ? _context.now().add(const Duration(minutes: 10))
          : DateTime.fromMillisecondsSinceEpoch(expirySeconds * 1000);
      if (!expires.isAfter(_context.now())) {
        throw StateError(
          'La fuente devolvió una URL de audio vencida. No se inició la reproducción.',
        );
      }
      if (_context.streamCache.length >= 32) {
        _context.streamCache.remove(_context.streamCache.keys.first);
      }
      _context.streamCache[videoId] = (audio: audio, expires: expires);
      return audio;
    } finally {
      _context.startingJobs.remove(jobId);
      final jobs = _context.resolveJobs[videoId];
      jobs?.remove(jobId);
      if (jobs?.isEmpty ?? false) _context.resolveJobs.remove(videoId);
      _context.cancelled.remove(jobId);
    }
  }

  void invalidate(Track track) =>
      _context.streamCache.remove(YtDlpUrls.videoId(track));

  bool isExpired(Track track) {
    final cached = _context.streamCache[YtDlpUrls.videoId(track)];
    if (cached == null) return false;
    final uri = Uri.tryParse(cached.audio.input);
    final seconds = int.tryParse(
      uri?.queryParameters['expire'] ?? uri?.queryParameters['expires'] ?? '',
    );
    return seconds != null &&
        !_context.now().isBefore(
          DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
        );
  }
}
