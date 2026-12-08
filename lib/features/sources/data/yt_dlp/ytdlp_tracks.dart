import 'dart:convert';

import 'package:aurora_music/core/artwork_metadata.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_native.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_process.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_urls.dart';

/// Translates yt-dlp JSON entries into [Track] values.
class YtDlpTrackMapper {
  const YtDlpTrackMapper();

  Track fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    return Track(
      id: 'yt:$id',
      title: json['title']?.toString() ?? 'Sin título',
      artist:
          (json['artist'] ?? json['uploader'] ?? json['channel'] ?? 'YouTube')
              .toString(),
      duration: Duration(
        milliseconds: ((json['duration'] as num? ?? 0) * 1000).round(),
      ),
      artworkUrl: selectArtworkUrl(json),
      pageUrl: 'https://www.youtube.com/watch?v=$id',
    );
  }

  /// Prefer declared resolution; lower quality YouTube defaults are fallback.
  static String? selectArtworkUrl(Map<String, dynamic> json) {
    final candidates = <({String url, double width, bool lowQuality})>[];
    void add(Object? value, [Object? width]) {
      if (value is! String) return;
      final uri = Uri.tryParse(value);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        return;
      }
      final file = uri.pathSegments.lastOrNull?.toLowerCase() ?? '';
      final lowQuality =
          file.contains('hqdefault') || file.contains('mqdefault');
      final fallback = artworkWidthHint(value).toDouble();
      final pixels = width is num && width.isFinite && width > 0
          ? width.toDouble()
          : fallback;
      candidates.add((url: value, width: pixels, lowQuality: lowQuality));
    }

    final thumbnails = json['thumbnails'];
    if (thumbnails is List) {
      for (final entry in thumbnails.whereType<Map>()) {
        add(entry['url'], entry['width']);
      }
    }
    add(json['thumbnail']);
    if (candidates.isEmpty) return null;
    final hasPreferred = candidates.any(
      (image) => !image.lowQuality && image.width >= 500,
    );
    final selected =
        candidates.where((image) => !hasPreferred || !image.lowQuality).toList()
          ..sort((a, b) => b.width.compareTo(a.width));
    return selected.first.url;
  }
}

/// Searches and lists YouTube tracks with a short metadata cache.
class YtDlpCatalog {
  YtDlpCatalog({
    required YtDlpContext context,
    required YtDlpNativeGateway native,
    required YtDlpProcessRunner runner,
    YtDlpTrackMapper mapper = const YtDlpTrackMapper(),
  }) : _context = context,
       _native = native,
       _runner = runner,
       _mapper = mapper;

  final YtDlpContext _context;
  final YtDlpNativeGateway _native;
  final YtDlpProcessRunner _runner;
  final YtDlpTrackMapper _mapper;

  Future<List<Track>> search(String query, {int limit = 20}) async {
    final text = query.trim();
    if (text.isEmpty) return [];
    if (text.length > 500) {
      throw ArgumentError('La búsqueda es demasiado larga.');
    }
    final count = limit.clamp(1, 50);
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text)) {
      return _listing(
        YtDlpUrls.validateYouTube(text).toString(),
        count,
        'playlist',
      );
    }
    return _listing('ytsearch$count:$text', count, 'search');
  }

  Future<List<Track>> importPlaylist(Uri url) => _listing(
    YtDlpUrls.validateYouTube(url.toString()).toString(),
    200,
    'playlist',
  );

  Future<List<Track>> _listing(String target, int limit, String method) {
    final key = '$method:$limit:$target';
    final cached = _context.listingCache[key];
    if (cached != null && _context.now().isBefore(cached.expires)) {
      return Future.value(List.of(cached.tracks));
    }
    return _context.listingRequests.putIfAbsent(key, () {
      final future = _fetchListing(target, limit, method).then((tracks) {
        if (_context.listingCache.length >= 64) {
          _context.listingCache.remove(_context.listingCache.keys.first);
        }
        _context.listingCache[key] = (
          tracks: List.unmodifiable(tracks),
          expires: _context.now().add(const Duration(minutes: 5)),
        );
        return tracks;
      });
      return future.whenComplete(() {
        _context.listingRequests.remove(key);
      });
    });
  }

  Future<List<Track>> _fetchListing(
    String target,
    int limit,
    String method,
  ) async {
    final String raw;
    if (_context.isAndroid) {
      raw = await _native.native(method, {'target': target, 'limit': limit});
    } else {
      raw = await _runner.run([
        '--flat-playlist',
        '--dump-single-json',
        '--playlist-end',
        '$limit',
        '--',
        target,
      ]);
    }
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return ((data['entries'] as List?) ?? [data])
        .whereType<Map>()
        .map((e) => _mapper.fromJson(Map<String, dynamic>.from(e)))
        .where((t) => t.id != 'yt:')
        .take(limit)
        .toList();
  }
}
