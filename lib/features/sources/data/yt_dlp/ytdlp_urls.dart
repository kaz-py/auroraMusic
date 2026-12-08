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

  static String? targetVideoId(String target) {
    final uri = Uri.parse(target);
    return uri.host == 'youtu.be'
        ? uri.pathSegments.firstOrNull
        : uri.queryParameters['v'];
  }
}
