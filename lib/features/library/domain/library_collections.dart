import 'package:aurora_music/core/models.dart';

/// Id prefix of the playlists created by the Spotify import, which identifies
/// the ones saved before [MusicPlaylist.origin] existed.
const spotifyPlaylistIdPrefix = 'spotify_list_';

/// Where [playlist] came from, or null when the user created it.
PlaylistOrigin? playlistOriginOf(MusicPlaylist playlist) =>
    playlist.origin ??
    (playlist.id.startsWith(spotifyPlaylistIdPrefix)
        ? PlaylistOrigin.spotify
        : null);

/// An album made of the tracks the user keeps in the library.
class LibraryAlbum {
  const LibraryAlbum({
    required this.title,
    required this.artist,
    required this.tracks,
  });

  final String title;
  final String artist;
  final List<Track> tracks;

  /// Identity across rebuilds.
  String get key => _albumKey(title, artist);
}

String _albumKey(String title, String artist) =>
    '${title.trim().toLowerCase()}\u0000${artist.trim().toLowerCase()}';

/// Albums of the saved tracks: liked, in a playlist or downloaded. Tracks that
/// were only played do not make an album show up.
List<LibraryAlbum> libraryAlbums({
  required List<Track> tracks,
  required Set<String> favoriteIds,
  required List<MusicPlaylist> playlists,
  bool includePlaylistOnly = true,
}) {
  final inPlaylists = {for (final p in playlists) ...p.trackIds};
  final grouped = <String, List<Track>>{};
  for (final track in tracks) {
    final liked = favoriteIds.contains(track.id);
    if (!includePlaylistOnly && !track.inLibrary && !liked) continue;
    final title = track.album?.trim() ?? '';
    final saved = track.isLocal || liked || inPlaylists.contains(track.id);
    if (title.isEmpty || !saved) continue;
    (grouped[_albumKey(title, track.artist)] ??= []).add(track);
  }
  return [
    for (final group in grouped.values)
      LibraryAlbum(
        title: group.first.album!.trim(),
        artist: group.first.artist,
        tracks: group,
      ),
  ];
}

/// The most recently liked track that is still in the library.
/// [favoriteIds] keeps the order in which they were added.
Track? latestFavorite(Set<String> favoriteIds, List<Track> tracks) {
  final byId = {for (final t in tracks) t.id: t};
  for (final id in favoriteIds.toList().reversed) {
    final track = byId[id];
    if (track != null) return track;
  }
  return null;
}

/// Id prefix of the audio files the user imported from the device.
const importedFileIdPrefix = 'local_';

/// True for a file the user brought in, as opposed to a download of Aurora.
bool isImportedFile(Track track) => track.id.startsWith(importedFileIdPrefix);
