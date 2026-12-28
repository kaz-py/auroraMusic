import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/lyrics/data/lyrics_adjust_store.dart';
import 'package:aurora_music/features/lyrics/data/lyrics_cache.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_lrc.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_match.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_models.dart';
import 'package:aurora_music/features/lyrics/data/lyrics_network.dart';

export 'package:aurora_music/features/lyrics/domain/lyrics_match.dart'
    show LyricsConfidence;
export 'package:aurora_music/features/lyrics/domain/lyrics_models.dart';

class LyricsService {
  LyricsService({
    HttpClient Function()? clientFactory,
    this.backoff = const Duration(milliseconds: 400),
    this.retries = 2,
    this.now = DateTime.now,
  }) : _clientFactory = clientFactory ?? HttpClient.new;
  static const maxBytes = 1024 * 1024;
  static const timeout = Duration(seconds: 3);
  static const negativeTtl = Duration(hours: 24);
  static const maxCacheFiles = 400;

  /// A saved lyric newer than this is used without querying the network.
  static const freshTtl = Duration(days: 30);
  // shortcut: fixed version, not read from package_info; update on release.
  static const userAgent = lyricsUserAgent;
  final HttpClient Function() _clientFactory;
  final Duration backoff;
  final int retries;
  final DateTime Function() now;
  bool _disposed = false;
  int _generation = 0;
  final Set<HttpClient> _clients = {};

  late final _cache = LyricsCache(
    now: now,
    maxBytes: maxBytes,
    maxCacheFiles: maxCacheFiles,
    isDisposed: _isDisposed,
  );
  late final _adjust = LyricsAdjustStore();
  late final _fetcher = LyricsFetcher(
    backoff: backoff,
    retries: retries,
    timeout: timeout,
    maxBytes: maxBytes,
    isDisposed: _isDisposed,
  );

  bool _isDisposed() => _disposed;

  // ---- LRC ------------------------------------------------------------

  static List<LyricLine> parseLrc(String input) => LyricsFormat.parseLrc(input);

  // ---- queries --------------------------------------------------------

  static LyricsQuery queryFor(Track track) {
    final artist = cleanArtist(track.artist);
    return (
      artist: artist,
      title: cleanTitle(track.title, artist: track.artist),
      album: (track.album ?? '').trim(),
      seconds: track.duration.inSeconds,
    );
  }

  /// Cache first: a saved lyric younger than [freshTtl] (or chosen/imported by
  /// hand, without expiry) is returned instantly, without the network. A recent
  /// negative ([negativeTtl]) returns "no lyrics" without the network. If the
  /// saved one expired, or with [force], the LRCLIB get → LRCLIB search →
  /// lyrics.ovh cascade runs; the expired one is the fallback (network down, or
  /// slow response via [onInterim]) and is corrected with every new response.
  /// A manual lyric is never overwritten unless [force]. Throws if everything
  /// failed on the network and there is no cache.
  Future<LyricsResult> load(
    Track track,
    Directory root, {
    bool force = false,
    void Function(LyricsResult cached)? onInterim,
    Duration slowAfter = const Duration(seconds: 3),
  }) async {
    final generation = _begin();
    bool stale() => _disposed || generation != _generation;
    const none = LyricsResult(LyricsKind.notFound);
    final cached = await _cache.read(track, root);
    if (stale()) return none;
    if (cached != null && !force) {
      if (cached.negative && now().difference(cached.at) < negativeTtl) {
        return none; // LRCLIB already confirmed it does not exist < 24 h ago
      }
      if (cached.manual && !cached.negative) return cached.result.asCached();
      if (!cached.negative && now().difference(cached.at) < freshTtl) {
        return cached.result.asCached();
      }
    }
    final backup = cached == null || cached.negative
        ? null
        : cached.result.asCached();
    Timer? slow;
    if (backup != null && onInterim != null) {
      slow = Timer(slowAfter, () {
        if (!stale()) onInterim(backup);
      });
    }
    final q = queryFor(track);
    HttpClient? client;
    Object? lastError;
    try {
      client = _clientFactory()..connectionTimeout = timeout;
      _clients.add(client);
      final http = client;
      LyricsResult? found;
      Future<void> step(Future<LyricsResult?> Function() run) async {
        if (found != null || stale()) return;
        try {
          found = await run();
        } catch (e) {
          lastError = e;
        }
      }

      await step(() => _fetcher.lrclibGet(http, q));
      await step(
        () async => (await _fetcher.lrclibSearch(http, q, best: true))?.$1,
      );
      await step(() => _fetcher.ovh(http, q));
      if (stale()) return none;
      final hit = found;
      if (hit != null) {
        await _cache.write(track, root, hit); // corrects the previous cache
        return hit;
      }
      if (backup != null) return backup;
      if (lastError != null) throw lastError!;
      await _cache.writeNegative(track, root);
      return none;
    } catch (_) {
      if (stale()) return none; // request aborted by a track change
      if (backup != null) return backup;
      rethrow;
    } finally {
      slow?.cancel();
      if (client != null) {
        _clients.remove(client);
        client.close(force: true);
      }
    }
  }

  int _begin() {
    // A new load aborts the requests of the previous one.
    for (final c in _clients) {
      c.close(force: true);
    }
    _clients.clear();
    return ++_generation;
  }

  /// Candidates from LRCLIB to pick by hand (most likely first).
  Future<List<LyricsCandidate>> candidates(Track track) async {
    final generation = _begin();
    final client = _clientFactory()..connectionTimeout = timeout;
    _clients.add(client);
    try {
      final r = await _fetcher.lrclibSearch(
        client,
        queryFor(track),
        best: false,
      );
      return _disposed || generation != _generation
          ? const []
          : (r?.$2 ?? const []);
    } finally {
      _clients.remove(client);
      client.close(force: true);
    }
  }

  Future<LyricsResult> choose(
    Track track,
    Directory root,
    LyricsCandidate c,
  ) async {
    final result = LyricsFormat.result(
      c.content,
      c.source,
      LyricsConfidence.medium,
    );
    await _cache.write(track, root, result, raw: c.content, manual: true);
    return result;
  }

  // ---- shared sync (artist mode and Vinyl card) ------------------------

  /// Spreads the lines of an untimed lyric across the track (without the first
  /// and last 6 %). Without a duration there is nothing to spread.
  static List<LyricLine> spreadLines(String text, Duration total) =>
      LyricsFormat.spreadLines(text, total);

  /// The lyric arrived unsynced: LRCLIB usually has it synced but discards it
  /// when the duration differs by more than 3 s (videos with an intro). It
  /// looks among the candidates for a synced one matching title, artist and a
  /// reasonable duration (±20 s) and saves it as manually chosen. `null` if
  /// there is none. Errors propagate: the caller decides.
  Future<LyricsResult?> upgradeToSynced(Track track, Directory root) async {
    final found = await candidates(track);
    final total = track.duration.inSeconds;
    final fits =
        found
            .where(
              (c) =>
                  c.synced &&
                  c.score >= .65 &&
                  (total == 0 || (c.seconds - total).abs() <= 20),
            )
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));
    if (fits.isEmpty) return null;
    final result = await choose(track, root, fits.first);
    if (result.kind != LyricsKind.synced) return null;
    // The lyric is from a shorter version (the video usually has an intro):
    // its timings run ahead by that difference. It starts from that offset
    // until the audio analysis measures it for real.
    // shortcut: assumes the difference is an intro, not an outro.
    final gap = total - fits.first.seconds;
    if (gap > syncToleranceSeconds && await readAdjust(track, root) == null) {
      await writeAdjust(
        track,
        root,
        LyricsAdjust(source: 'duration', shiftMs: gap * 1000),
      );
    }
    return result;
  }

  // ---- per-track timing adjustment --------------------------------------

  /// Saved adjustment for [track] (by duration or measured from the audio).
  Future<LyricsAdjust?> readAdjust(Track track, Directory root) =>
      _adjust.read(track, root);

  Future<void> writeAdjust(Track track, Directory root, LyricsAdjust adjust) =>
      _adjust.write(track, root, adjust);

  /// [raw] (as it came from the network or the cache) with the track's
  /// adjustment applied. Idempotent: always starts from the unadjusted lyric.
  Future<LyricsResult> adjusted(
    Track track,
    Directory root,
    LyricsResult raw,
  ) async {
    if (raw.kind != LyricsKind.synced && raw.kind != LyricsKind.plain) {
      return raw;
    }
    final adjust = await _adjust.read(track, root);
    return adjust == null ? raw : applyAdjust(raw, adjust);
  }

  /// Non-empty lines of an untimed lyric (the same lines that get aligned).
  static List<String> plainRows(String text) => LyricsFormat.plainRows(text);

  static LyricsResult applyAdjust(LyricsResult raw, LyricsAdjust adjust) =>
      LyricsFormat.applyAdjust(raw, adjust);

  // ---- manual import ------------------------------------------------------

  Future<LyricsResult?> importFile(Track track, Directory root) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['lrc', 'txt'],
    );
    if (files.isEmpty || files.first.path == null || _disposed) return null;
    final source = File(files.first.path!);
    final input = source.openRead(0, maxBytes + 1);
    final builder = BytesBuilder(copy: false);
    await for (final chunk in input) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        throw const FormatException('Choose a lyrics file up to 1 MiB.');
      }
    }
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) {
      throw const FormatException('Choose a lyrics file up to 1 MiB.');
    }
    final content = utf8.decode(bytes, allowMalformed: false);
    final result = LyricsFormat.result(
      content,
      'Archivo local',
      LyricsConfidence.high,
    );
    await _cache.write(track, root, result, raw: content, manual: true);
    return result;
  }

  void dispose() {
    _disposed = true;
    _generation++;
    for (final client in _clients) {
      client.close(force: true);
    }
    _clients.clear();
  }
}
