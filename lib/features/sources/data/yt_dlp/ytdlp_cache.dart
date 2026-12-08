import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:aurora_music/bridge/api/cache.dart' as rust;
import 'package:aurora_music/bridge/api/media.dart' as media;
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_native.dart';

/// Owns the private audio cache: probing, pruning and disk limits.
class YtDlpAudioCache {
  YtDlpAudioCache({
    required YtDlpContext context,
    required YtDlpNativeGateway native,
  }) : _context = context,
       _native = native;

  final YtDlpContext _context;
  final YtDlpNativeGateway _native;

  static const maxBytes = 512 * 1024 * 1024;

  static bool durationMatches(Duration actual, Duration expected) =>
      expected <= Duration.zero ||
      (actual.inMilliseconds - expected.inMilliseconds).abs() <=
          (expected.inMilliseconds * 0.02).clamp(5000, 10000);

  Future<Duration?> cachedDuration(
    File file, {
    Duration expectedDuration = Duration.zero,
  }) async {
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return null;
    }
    if (await file.length() > maxBytes) return null;
    final duration = await audioDuration(file);
    return duration != null && durationMatches(duration, expectedDuration)
        ? duration
        : null;
  }

  Future<Directory> directory() async {
    final support = await getApplicationSupportDirectory();
    await support.create(recursive: true);
    final supportPath = await support.resolveSymbolicLinks();
    final cache = Directory(p.join(supportPath, 'yt-dlp-audio'));
    await cache.create(recursive: true);
    final cachePath = await cache.resolveSymbolicLinks();
    if (!p.isWithin(supportPath, cachePath)) {
      throw StateError('La carpeta de audio en caché no es segura.');
    }
    return cache;
  }

  Future<Duration?> audioDuration(File file) async {
    final override = _context.audioDurationOverride;
    if (override != null) return override(file);
    if (_context.isAndroid) {
      try {
        final duration = int.tryParse(
          await _native.native('probeAudio', {'path': file.absolute.path}),
        );
        return duration == null || duration <= 0
            ? null
            : Duration(milliseconds: duration);
      } on StateError {
        return null;
      }
    }
    final result = await media.mediaProbeDuration(path: file.path);
    final seconds = result.seconds;
    if (!result.ok || seconds == null || !seconds.isFinite || seconds <= 0) {
      return null;
    }
    return Duration(milliseconds: (seconds * 1000).round());
  }

  Future<void> prune(
    Directory cache, {
    File? protect,
    int reserveBytes = 0,
  }) async {
    final report = rust.pruneAudioCache(
      dir: cache.path,
      maxBytes: maxBytes,
      reserveBytes: reserveBytes,
      protected: [
        if (protect != null) protect.path,
        if (_context.progressive != null) _context.progressive!.file.path,
      ],
    );
    if (report.noSpace) {
      throw StateError('No hay espacio disponible en la cache de audio.');
    }
  }

  Future<({int bytes, int files})> info() async {
    final info = rust.audioCacheInfo(dir: (await directory()).path);
    return (bytes: info.bytes, files: info.files);
  }

  Future<int> clear({String? protectedPath}) async {
    if (_context.clearingCache || _context.activeOperations > 0) {
      throw StateError('Espera a que terminen las operaciones de audio.');
    }
    _context.clearingCache = true;
    try {
      final cache = await directory();
      final effectivePath =
          protectedPath == _context.progressive?.uri.toString()
          ? _context.progressive?.file.path
          : protectedPath;
      return rust.clearAudioCache(dir: cache.path, protected: effectivePath);
    } finally {
      _context.clearingCache = false;
    }
  }
}
