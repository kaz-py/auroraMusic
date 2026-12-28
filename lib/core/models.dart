enum RepeatMode { off, all, one }

enum DownloadStatus { queued, downloading, completed, failed, cancelled }

final artistSeparator = RegExp(
  r'\s*[,;&]\s*|\s+(?:x\s+|(?:feat(?:uring)?|ft)(?:\.\s*|\s+))',
  caseSensitive: false,
);

/// Primer artista de «A, B feat. C» (YouTube Music los lista juntos).
String primaryArtist(String artist) =>
    artist.substring(0, artistSeparator.firstMatch(artist)?.start).trim();

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.duration = Duration.zero,
    this.artworkUrl,
    this.pageUrl,
    this.localPath,
    this.album,
    this.genres = const [],
    this.spotifyUri,
    this.spotifyMatchPending = false,
    this.inLibrary = true,
  });
  final String id;
  final String title;
  final String artist;
  final Duration duration;
  final String? artworkUrl;
  final String? pageUrl;
  final String? localPath;
  final String? album;
  final List<String> genres;
  final String? spotifyUri;
  final bool spotifyMatchPending;
  final bool inLibrary;
  bool get isPendingSpotifyMatch => spotifyMatchPending;
  bool get isLocal => localPath != null;
  Track copyWith({
    String? localPath,
    Duration? duration,
    String? artworkUrl,
    bool clearLocalPath = false,
    String? pageUrl,
    String? spotifyUri,
    bool? spotifyMatchPending,
    bool? inLibrary,
    List<String>? genres,
  }) => Track(
    id: id,
    title: title,
    artist: artist,
    duration: duration ?? this.duration,
    artworkUrl: artworkUrl ?? this.artworkUrl,
    pageUrl: pageUrl ?? this.pageUrl,
    localPath: clearLocalPath ? null : localPath ?? this.localPath,
    album: album,
    genres: genres ?? this.genres,
    spotifyUri: spotifyUri ?? this.spotifyUri,
    spotifyMatchPending: spotifyMatchPending ?? this.spotifyMatchPending,
    inLibrary: inLibrary ?? this.inLibrary,
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'durationMs': duration.inMilliseconds,
    'artworkUrl': artworkUrl,
    'pageUrl': pageUrl,
    'localPath': localPath,
    'album': album,
    'genres': genres,
    'spotifyUri': spotifyUri,
    'spotifyMatchPending': spotifyMatchPending,
    'inLibrary': inLibrary,
  };
  factory Track.fromJson(Map<String, dynamic> json) => Track(
    id: json['id'] as String,
    title: json['title'] as String,
    artist: json['artist'] as String,
    duration: Duration(
      milliseconds: (json['durationMs'] as num?)?.toInt() ?? 0,
    ),
    artworkUrl: json['artworkUrl'] as String?,
    pageUrl: json['pageUrl'] as String?,
    localPath: json['localPath'] as String?,
    album: json['album'] as String?,
    genres: (json['genres'] as List?)?.whereType<String>().toList() ?? const [],
    spotifyUri: json['spotifyUri'] as String?,
    spotifyMatchPending: json['spotifyMatchPending'] as bool? ?? false,
    inLibrary: json['inLibrary'] as bool? ?? true,
  );
}

/// Where a playlist came from when the user did not create it by hand.
enum PlaylistOrigin { spotify, link, friend }

class MusicPlaylist {
  const MusicPlaylist({
    required this.id,
    required this.name,
    this.trackIds = const [],
    this.photoPath,
    this.description,
    this.origin,
  });
  final String id;
  final String name;
  final List<String> trackIds;

  /// Foto elegida por el usuario. No va en la tabla: el controlador la guarda
  /// en un mapa de preferencias y la inyecta al cargar/reemplazar.
  final String? photoPath;

  /// Null: never written. Empty: removed by the user (so the sync can tell it
  /// apart from a copy made by a version without descriptions).
  final String? description;
  final PlaylistOrigin? origin;

  MusicPlaylist copyWith({
    String? name,
    List<String>? trackIds,
    String? description,
  }) => MusicPlaylist(
    id: id,
    name: name ?? this.name,
    trackIds: trackIds ?? this.trackIds,
    photoPath: photoPath,
    description: description ?? this.description,
    origin: origin,
  );

  MusicPlaylist withPhoto(String? path) => MusicPlaylist(
    id: id,
    name: name,
    trackIds: trackIds,
    photoPath: path,
    description: description,
    origin: origin,
  );
}

class DownloadJob {
  DownloadJob({
    required this.id,
    required this.track,
    this.status = DownloadStatus.queued,
    this.progress = 0,
    this.error,
    this.localPath,
    this.destinationRoot,
    this.playlistId,
  });
  final String id;
  final String? playlistId;
  Track track;
  DownloadStatus status;
  bool get isActive =>
      status == DownloadStatus.queued || status == DownloadStatus.downloading;
  double progress;
  String? error;
  String? localPath;
  String? destinationRoot;
}

class ResolvedAudio {
  const ResolvedAudio({
    required this.input,
    this.headers = const {},
    this.duration = Duration.zero,
    this.validateCompletion,
  });
  final String input;
  final Map<String, String> headers;

  /// Progressive input must finish validation before a decoder EOF is trusted.
  final Future<void> Function()? validateCompletion;
  final Duration duration;
}
