import 'package:aurora_music/core/models.dart';

/// YouTube URL validation and video id extraction.
class YtDlpUrls {
  static final _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

  static bool isValidVideoId(String id) => _videoIdPattern.hasMatch(id);

  static Uri validateYouTube(String value) {
    final uri = Uri.tryParse(value);
    const hosts = {
      'youtube.com',
      'www.youtube.com',
      'music.youtube.com',
      'm.youtube.com',
      'youtu.be',
    };
    if (uri == null ||
        uri.scheme != 'https' ||
        !hosts.contains(uri.host.toLowerCase()) ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443)) {
      throw ArgumentError('Usa un enlace HTTPS de YouTube.');
    }
    return uri;
  }

  /// Accepts a single public video URL, never a Music page or playlist.
  static Uri validateVideoUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        !const {
          'www.youtube.com',
          'youtu.be',
        }.contains(uri.host.toLowerCase()) ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443) ||
        uri.queryParameters.containsKey('list')) {
      throw ArgumentError(
        'Usa un enlace HTTPS público de un video de YouTube.',
      );
    }
    final id = uri.host.toLowerCase() == 'youtu.be'
        ? (uri.pathSegments.length == 1 ? uri.pathSegments.single : '')
        : uri.path == '/watch'
        ? uri.queryParameters['v'] ?? ''
        : uri.pathSegments.length == 2 &&
              const {'shorts', 'live', 'embed'}.contains(uri.pathSegments[0])
        ? uri.pathSegments[1]
        : '';
    if (!_videoIdPattern.hasMatch(id) ||
        (uri.host.toLowerCase() == 'www.youtube.com' &&
            uri.path == '/watch' &&
            uri.queryParametersAll.entries.any(
              (entry) =>
                  (entry.key != 'v' &&
                      entry.key != 't' &&
                      entry.key != 'start') ||
                  entry.value.length != 1,
            ))) {
      throw ArgumentError('El enlace debe identificar un solo video público.');
    }
    return uri;
  }

  static String? videoId(Track track) {
    final page = Uri.tryParse(track.pageUrl ?? '');
    return page?.host == 'youtu.be'
        ? page?.pathSegments.firstOrNull
        : page?.queryParameters['v'];
  }

  /// Only the public video ID travels between friends, never a source URL.
  static String? shareId(Track track) {
    if (track.isLocal || track.isPendingSpotifyMatch) return null;
    if (track.id.startsWith('yt:')) {
      final id = track.id.substring(3);
      return isValidVideoId(id) ? id : null;
    }
    final page = track.pageUrl;
    if (page == null) return isValidVideoId(track.id) ? track.id : null;
    try {
      final uri = validateYouTube(page);
      final id = uri.host == 'youtu.be'
          ? uri.pathSegments.firstOrNull
          : uri.queryParameters['v'];
      return id != null && isValidVideoId(id) ? id : null;
    } on ArgumentError {
      return null;
    }
  }

  static String? sharedPage(String trackId, [Object? videoId]) {
    final id = trackId.startsWith('yt:')
        ? trackId.substring(3)
        : videoId ?? trackId;
    return id is String && isValidVideoId(id)
        ? 'https://music.youtube.com/watch?v=$id'
        : null;
  }

  static String? targetVideoId(String target) {
    final uri = Uri.parse(target);
    return uri.host == 'youtu.be'
        ? uri.pathSegments.firstOrNull
        : uri.queryParameters['v'];
  }
}
