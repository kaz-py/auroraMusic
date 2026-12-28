import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/domain/library_collections.dart';

String _originLabel(PlaylistOrigin origin) => switch (origin) {
  PlaylistOrigin.spotify => 'Importada de Spotify',
  PlaylistOrigin.link => 'Importada por enlace',
  PlaylistOrigin.friend => 'De un amigo',
};

/// Second line of a playlist tile in the library grid.
String modernPlaylistSubtitle(MusicPlaylist playlist) {
  final origin = playlistOriginOf(playlist);
  return origin == null
      ? 'Lista, ${playlist.trackIds.length} canciones'
      : _originLabel(origin);
}

/// Line above the title of a playlist, or of the liked songs when null.
String modernPlaylistKind(MusicPlaylist? playlist) {
  if (playlist == null) return 'Lista, tus favoritas';
  final origin = playlistOriginOf(playlist);
  return origin == null ? 'Lista, creada por vos' : _originLabel(origin);
}

String modernAlbumSubtitle(LibraryAlbum album) => 'Álbum de ${album.artist}';
