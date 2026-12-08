import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora_music/features/lyrics/domain/lyrics_lrc.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_match.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_models.dart';

/// Version is fixed on purpose; update it when the app version changes.
const lyricsUserAgent = 'Aurora/1.4.0 (https://github.com/kaz-py/auroraMusic)';

/// Provider access for LRCLIB and lyrics.ovh.
class LyricsFetcher {
  LyricsFetcher({
    required this.backoff,
    required this.retries,
    required this.timeout,
    required this.maxBytes,
    required this.isDisposed,
  });

  final Duration backoff;
  final int retries;
  final Duration timeout;
  final int maxBytes;
  final bool Function() isDisposed;

  Future<LyricsResult?> lrclibGet(HttpClient client, LyricsQuery q) async {
    final data = await _getJson(
      client,
      Uri.https('lrclib.net', '/api/get', {
        'artist_name': q.artist,
        'track_name': q.title,
        if (q.album.isNotEmpty) 'album_name': q.album,
        if (q.seconds > 0) 'duration': '${q.seconds}',
      }),
    );
    if (data is! Map<String, dynamic>) return null;
    return _fromLrclib(data, q);
  }

  LyricsResult? _fromLrclib(Map<String, dynamic> d, LyricsQuery q) {
    final m = _score(d, q);
    if (!m.acceptable) return null;
    if (d['instrumental'] == true) {
      return const LyricsResult(LyricsKind.instrumental, source: 'LRCLIB');
    }
    final synced = d['syncedLyrics'], plain = d['plainLyrics'];
    final useSynced = synced is String && synced.trim().isNotEmpty && m.syncOk;
    final content = useSynced ? synced : (plain is String ? plain : '');
    if (content.trim().isEmpty) return null;
    return LyricsFormat.result(
      content,
      'LRCLIB',
      m.confidence,
      allowSync: useSynced,
    );
  }

  LyricsMatch _score(Map<String, dynamic> d, LyricsQuery q) =>
      scoreLyricsCandidate(
        wantedArtist: q.artist,
        wantedTitle: q.title,
        wantedSeconds: q.seconds,
        artist: '${d['artistName'] ?? ''}',
        title: '${d['trackName'] ?? d['name'] ?? ''}',
        seconds: d['duration'] is num ? d['duration'] as num : null,
      );

  /// Best acceptable candidate (synced preferred) and the scored list.
  Future<(LyricsResult, List<LyricsCandidate>)?> lrclibSearch(
    HttpClient client,
    LyricsQuery q, {
    required bool best,
  }) async {
    var data = await _getJson(
      client,
      Uri.https('lrclib.net', '/api/search', {
        'track_name': q.title,
        'artist_name': q.artist,
      }),
    );
    if (data is! List || data.isEmpty) {
      data = await _getJson(
        client,
        Uri.https('lrclib.net', '/api/search', {'q': '${q.artist} ${q.title}'}),
      );
    }
    if (data is! List) return null;
    final scored = <(Map<String, dynamic>, LyricsMatch)>[];
    for (final e in data.take(40)) {
      if (e is Map<String, dynamic>) scored.add((e, _score(e, q)));
    }
    double rank((Map<String, dynamic>, LyricsMatch) c) {
      final s = c.$1['syncedLyrics'];
      return c.$2.score +
          (s is String && s.trim().isNotEmpty && c.$2.syncOk ? .08 : 0);
    }

    scored.sort((a, b) => rank(b).compareTo(rank(a)));
    final good = scored.where((c) => c.$2.acceptable).toList();
    if (best) {
      for (final c in good) {
        final r = _fromLrclib(c.$1, q);
        if (r != null) return (r, const <LyricsCandidate>[]);
      }
      return null;
    }
    return (
      const LyricsResult(LyricsKind.notFound),
      [
        for (final c in scored)
          if (_content(c.$1).isNotEmpty)
            LyricsCandidate(
              title: '${c.$1['trackName'] ?? c.$1['name'] ?? ''}',
              artist: '${c.$1['artistName'] ?? ''}',
              album: '${c.$1['albumName'] ?? ''}',
              seconds: (c.$1['duration'] as num?)?.round() ?? 0,
              content: _content(c.$1),
              synced: _syncedOf(c.$1).isNotEmpty,
              score: c.$2.score,
            ),
      ],
    );
  }

  static String _syncedOf(Map<String, dynamic> d) {
    final s = d['syncedLyrics'];
    return s is String ? s.trim() : '';
  }

  static String _content(Map<String, dynamic> d) {
    final s = _syncedOf(d);
    if (s.isNotEmpty) return s;
    final pl = d['plainLyrics'];
    return pl is String ? pl.trim() : '';
  }

  Future<LyricsResult?> ovh(HttpClient client, LyricsQuery q) async {
    if (q.artist.isEmpty || q.title.isEmpty) return null;
    final data = await _getJson(
      client,
      Uri.https(
        'api.lyrics.ovh',
        '/v1/${Uri.encodeComponent(q.artist)}/${Uri.encodeComponent(q.title)}',
      ),
    );
    final text = data is Map ? data['lyrics'] : null;
    if (text is! String || text.trim().isEmpty) return null;
    // lyrics.ovh offers no duration: medium-low confidence, never synced.
    return LyricsFormat.result(
      text,
      'lyrics.ovh',
      LyricsConfidence.low,
      allowSync: false,
    );
  }

  /// GET JSON with retries (network, 429, 5xx) and exponential backoff. 404 → null.
  Future<Object?> _getJson(HttpClient client, Uri uri) async {
    Object? error;
    for (var attempt = 0; attempt <= retries; attempt++) {
      if (isDisposed()) throw const HttpException('cancelled');
      try {
        final request = await client.getUrl(uri).timeout(timeout);
        request.headers.set(HttpHeaders.userAgentHeader, lyricsUserAgent);
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final response = await request.close().timeout(timeout);
        if (response.statusCode == 404) {
          await response.drain<void>();
          return null;
        }
        if (response.statusCode == 429 || response.statusCode >= 500) {
          await response.drain<void>();
          throw HttpException('${uri.host} responded ${response.statusCode}.');
        }
        if (response.statusCode != 200) {
          await response.drain<void>();
          return null; // 4xx other than 429: invalid request, no retry
        }
        final bytes = await _readBounded(response).timeout(timeout);
        try {
          return jsonDecode(utf8.decode(bytes));
        } on FormatException {
          return null; // odd response: treated as "no data"
        }
      } on FormatException {
        rethrow; // size exceeded: do not retry
      } catch (e) {
        error = e;
        if (attempt < retries) {
          await Future<void>.delayed(backoff * (1 << attempt));
        }
      }
    }
    throw error!;
  }

  Future<List<int>> _readBounded(HttpClientResponse response) async {
    if (response.contentLength > maxBytes) {
      throw const FormatException('Lyrics exceed 1 MiB.');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        throw const FormatException('Lyrics exceed 1 MiB.');
      }
    }
    return builder.takeBytes();
  }
}
