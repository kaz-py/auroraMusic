import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/bridge/api/cache.dart' as rust;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_lrc.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_match.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_models.dart';
import 'package:aurora_music/features/lyrics/data/lyrics_storage.dart';

/// On-disk and in-memory lyric cache entry.
class CachedLyrics {
  const CachedLyrics(
    this.result,
    this.at, {
    this.negative = false,
    this.manual = false,
  });
  final LyricsResult result;
  final DateTime at;
  final bool negative;

  /// Chosen or imported by the user: the network never overwrites it.
  final bool manual;
}

/// LRU memory cache plus the JSON files under `<root>/lyrics`.
class LyricsCache {
  LyricsCache({
    required this.now,
    required this.maxBytes,
    required this.maxCacheFiles,
    required this.isDisposed,
  });

  static const _maxMemory = 64;

  final DateTime Function() now;
  final int maxBytes;
  final int maxCacheFiles;
  final bool Function() isDisposed;

  final Map<String, CachedLyrics> _memory = {};

  void _remember(String key, CachedLyrics? c) {
    _memory.remove(key);
    if (c == null) return;
    _memory[key] = c;
    if (_memory.length > _maxMemory) _memory.remove(_memory.keys.first);
  }

  Future<CachedLyrics?> read(Track track, Directory root) async {
    final mem = _memoryKey(track, root);
    final hot = _memory[mem];
    if (hot != null) {
      _remember(mem, hot); // refresh LRU order
      return hot;
    }
    final read = await _readDisk(track, root);
    _remember(mem, read);
    return read;
  }

  String _memoryKey(Track track, Directory root) =>
      '${root.path}|${lyricsCacheKey(track)}';

  Future<CachedLyrics?> _readDisk(Track track, Directory root) async {
    try {
      final file = lyricsCacheFile(track, root);
      if (await file.exists() && await file.length() <= maxBytes * 2) {
        final j = jsonDecode(await file.readAsString());
        if (j is Map && j['k'] == lyricsCacheKey(track)) {
          unawaited(file.setLastModified(now()).catchError((_) {})); // LRU
          final at = DateTime.fromMillisecondsSinceEpoch(
            (j['at'] as num?)?.toInt() ?? 0,
          );
          final manual = j['manual'] == true;
          if (j['none'] == true) {
            return CachedLyrics(
              const LyricsResult(LyricsKind.notFound),
              at,
              negative: true,
            );
          }
          final source = '${j['source'] ?? ''}';
          if (j['instrumental'] == true) {
            return CachedLyrics(
              LyricsResult(LyricsKind.instrumental, source: source),
              at,
              manual: manual,
            );
          }
          final conf =
              LyricsConfidence.values.asNameMap()['${j['confidence']}'] ??
              LyricsConfidence.medium;
          final r = LyricsFormat.result(
            '${j['content'] ?? ''}',
            source,
            conf,
            allowSync: j['synced'] != false,
          );
          if (r.kind != LyricsKind.notFound) {
            return CachedLyrics(r, at, manual: manual);
          }
        }
      }
    } catch (_) {
      // Unreadable cache: ignore it and ask the network again.
    }
    return null;
  }

  Future<void> write(
    Track track,
    Directory root,
    LyricsResult r, {
    String? raw,
    bool manual = false,
  }) {
    final at = now();
    _remember(
      _memoryKey(track, root),
      r.kind == LyricsKind.notFound
          ? null
          : CachedLyrics(r, at, manual: manual),
    );
    return _write(track, root, {
      if (manual) 'manual': true,
      'k': lyricsCacheKey(track),
      'at': at.millisecondsSinceEpoch,
      'source': r.source,
      'confidence': r.confidence.name,
      if (r.kind == LyricsKind.instrumental) 'instrumental': true,
      'synced': r.kind == LyricsKind.synced,
      'content': raw ?? LyricsFormat.serialize(r),
    });
  }

  Future<void> writeNegative(Track track, Directory root) {
    final at = now();
    _remember(
      _memoryKey(track, root),
      CachedLyrics(const LyricsResult(LyricsKind.notFound), at, negative: true),
    );
    return _write(track, root, {
      'k': lyricsCacheKey(track),
      'at': at.millisecondsSinceEpoch,
      'none': true,
    });
  }

  Future<void> _write(
    Track track,
    Directory root,
    Map<String, Object?> data,
  ) async {
    if (isDisposed()) return;
    try {
      final dir = Directory(p.join(root.path, 'lyrics'))
        ..createSync(recursive: true);
      final bytes = utf8.encode(jsonEncode(data));
      if (bytes.length > maxBytes * 2) return;
      await lyricsCacheFile(track, root).writeAsBytes(bytes, flush: true);
      rust.pruneDirectory(
        dir: dir.path,
        maxFiles: maxCacheFiles,
        nameSuffix: '.json',
        excludeNames: const ['adjust.json'],
      );
    } catch (_) {
      // The cache is optional.
    }
  }
}
