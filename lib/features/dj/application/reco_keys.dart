import 'package:aurora_music/core/models.dart';

/// Stable identity keys of one track: its id plus every known alias (YouTube
/// video id, Spotify URI, canonical page URL). Two candidates that share any
/// key are the same song.
Set<String> recommendationTrackKeys(Track track) {
  final keys = {'id:${track.id}'};
  final spotify = track.spotifyUri;
  if (spotify != null && spotify.startsWith('spotify:track:')) {
    keys.add(spotify);
  }
  final uri = Uri.tryParse(track.pageUrl ?? '');
  if (uri == null || uri.host.isEmpty) return keys;
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final videoId = host == 'youtu.be'
      ? uri.pathSegments.firstOrNull
      : (host == 'youtube.com' || host == 'music.youtube.com') &&
            uri.path == '/watch'
      ? uri.queryParameters['v']
      : (host == 'youtube.com' || host == 'music.youtube.com') &&
            uri.pathSegments.length >= 2 &&
            const {'shorts', 'embed', 'live'}.contains(uri.pathSegments.first)
      ? uri.pathSegments[1]
      : null;
  if (videoId != null && videoId.isNotEmpty) {
    keys.add('youtube:$videoId');
  } else if (host == 'open.spotify.com' || host == 'spotify.com') {
    final path = uri.path.replaceFirst(RegExp(r'/$'), '');
    keys.add('page:$host$path');
    final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    final trackIndex = segments.indexOf('track');
    if (trackIndex >= 0 && segments.length > trackIndex + 1) {
      keys.add('spotify:track:${segments[trackIndex + 1]}');
    }
  } else {
    final query =
        {
          for (final entry in uri.queryParametersAll.entries)
            entry.key: List<String>.from(entry.value),
        }..removeWhere((key, _) {
          final lower = key.toLowerCase();
          return lower == 'si' ||
              lower == 'feature' ||
              lower == 'ref' ||
              lower == 'fbclid' ||
              lower == 'gclid' ||
              lower.startsWith('utm_');
        });
    final path = uri.path.replaceFirst(RegExp(r'/$'), '');
    final queryString = (query.keys.toList()..sort())
        .map((key) {
          final values = query[key]!..sort();
          return values.map((value) => '$key=$value').join('&');
        })
        .join('&');
    keys.add(
      'page:${uri.scheme.toLowerCase()}://$host$path'
      '${queryString.isEmpty ? '' : '?$queryString'}',
    );
  }
  return keys;
}

/// True when both tracks are the same song under any known identity.
bool recommendationTracksMatch(Track a, Track b) => recommendationTrackKeys(
  a,
).intersection(recommendationTrackKeys(b)).isNotEmpty;
