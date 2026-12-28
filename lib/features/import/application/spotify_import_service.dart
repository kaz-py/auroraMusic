import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/library/data/follow_repository.dart';
import 'package:aurora_music/features/library/data/library_database.dart';

/// Turns a parsed Spotify export into Aurora data:
/// liked songs become favourites, album/artist entries become followed
/// artists (the DJ uses them) and playlists become playlists. Every imported
/// track stays pending until it is matched to YouTube.
class SpotifyImportService {
  SpotifyImportService({
    required this.database,
    required this.state,
    required this.notify,
  });

  final LibraryDatabase database;
  final AppState state;
  final void Function() notify;

  FollowRepository? _follows;
  FollowRepository get _followRepository =>
      _follows ??= FollowRepository(database);

  /// Names added by this session, unioned with the shell's follow source.
  final _importedFollowKeys = <String>{};
  Set<String> Function()? _baseFollowKeys;

  Future<SpotifyImportSummary> importData(SpotifyImportResult result) async {
    final stamp =
        '${DateTime.now().microsecondsSinceEpoch}_${state.random.nextInt(1 << 32)}';
    final existingByKey = <String, String>{};
    for (final track in state.tracks) {
      existingByKey[_trackKey(track)] = track.id;
      existingByKey[_textKey(track.title, track.artist)] = track.id;
    }
    final newTracks = <Track>[];
    final favoriteIds = <String>{};
    final newPlaylists = <MusicPlaylist>[];
    final updatedPlaylists = <MusicPlaylist>[];

    String ensureTrack(
      SpotifyImportTrack imported, {
      required String prefix,
      required int sequence,
    }) {
      final uri = imported.uri;
      final textKey = _textKey(imported.title, imported.artist);
      final existing =
          (uri == null ? null : existingByKey[uri]) ?? existingByKey[textKey];
      if (existing != null) return existing;
      final id = uri != null
          ? 'spotify_${prefix}_${_uriId(uri)}'
          : 'spotify_${prefix}_${stamp}_$sequence';
      final track = Track(
        id: id,
        title: imported.title,
        artist: imported.artist,
        album: imported.album,
        spotifyUri: uri,
        spotifyMatchPending: true,
        inLibrary: prefix == 'liked',
      );
      newTracks.add(track);
      existingByKey[textKey] = id;
      if (uri != null) existingByKey[uri] = id;
      return id;
    }

    for (var i = 0; i < result.likedTracks.length; i++) {
      favoriteIds.add(
        ensureTrack(result.likedTracks[i], prefix: 'liked', sequence: i),
      );
    }

    for (var i = 0; i < result.playlists.length; i++) {
      final imported = result.playlists[i];
      final name = imported.name.trim().isEmpty
          ? 'Lista importada'
          : imported.name.trim();
      final trackIds = [
        for (var j = 0; j < imported.tracks.length; j++)
          ensureTrack(imported.tracks[j], prefix: 'list', sequence: j),
      ];
      final existing = state.playlists
          .where((playlist) => playlist.name == name)
          .firstOrNull;
      if (existing == null) {
        newPlaylists.add(
          MusicPlaylist(
            id: 'spotify_list_${stamp}_$i',
            name: name,
            trackIds: trackIds,
          ),
        );
      } else {
        final merged = [
          ...existing.trackIds,
          for (final id in trackIds)
            if (!existing.trackIds.contains(id)) id,
        ];
        updatedPlaylists.add(existing.copyWith(trackIds: merged));
      }
    }

    if (newTracks.isNotEmpty) {
      await database.saveTracksAndPlaylists(newTracks, newPlaylists);
    } else if (newPlaylists.isNotEmpty) {
      await database.saveTracksAndPlaylists(const [], newPlaylists);
    }
    for (final playlist in updatedPlaylists) {
      await database.savePlaylist(playlist);
    }
    for (final id in favoriteIds) {
      await database.setFavorite(id, true);
    }

    state.tracks.insertAll(0, newTracks);
    state.playlists.addAll(newPlaylists);
    for (final playlist in updatedPlaylists) {
      final index = state.playlists.indexWhere(
        (candidate) => candidate.id == playlist.id,
      );
      if (index >= 0) state.playlists[index] = playlist;
    }
    state.favoriteIds.addAll(favoriteIds);
    await _followArtists(result);
    notify();

    return SpotifyImportSummary(
      likedTracks: result.likedTracks.length,
      playlists: result.playlists.length,
      albums: result.albums.length,
      artists: result.artists.length,
      skipped: result.skipped,
      trackCount: result.trackCount,
      playlistIds: [
        for (final playlist in newPlaylists) playlist.id,
        for (final playlist in updatedPlaylists) playlist.id,
      ],
    );
  }

  /// Adds only the songs that are not in [target] yet. Existing tracks are
  /// reused by Spotify URI (or title + artist) so the library stays clean.
  Future<SpotifyReimportResult> reimport({
    required MusicPlaylist target,
    required List<SpotifyImportTrack> fetched,
  }) async {
    final stamp =
        '${DateTime.now().microsecondsSinceEpoch}_${state.random.nextInt(1 << 32)}';
    final existingByKey = <String, String>{};
    for (final track in state.tracks) {
      existingByKey[_trackKey(track)] = track.id;
      existingByKey[_textKey(track.title, track.artist)] = track.id;
    }
    final targetTracks = <String>{};
    for (final id in target.trackIds) {
      final track = state.tracks.where((item) => item.id == id).firstOrNull;
      if (track != null) {
        targetTracks
          ..add(_trackKey(track))
          ..add(_textKey(track.title, track.artist));
      }
    }
    final newTracks = <Track>[];
    final addedIds = <String>[];
    for (var i = 0; i < fetched.length; i++) {
      final imported = fetched[i];
      final textKey = _textKey(imported.title, imported.artist);
      if (targetTracks.contains(imported.uri ?? textKey) ||
          targetTracks.contains(textKey)) {
        continue;
      }
      targetTracks
        ..add(textKey)
        ..add(imported.uri ?? textKey);
      final existing =
          (imported.uri == null ? null : existingByKey[imported.uri]) ??
          existingByKey[textKey];
      if (existing != null) {
        if (!target.trackIds.contains(existing)) addedIds.add(existing);
        continue;
      }
      final id = imported.uri != null
          ? 'spotify_reimport_${_uriId(imported.uri!)}'
          : 'spotify_reimport_${stamp}_$i';
      final track = Track(
        id: id,
        title: imported.title,
        artist: imported.artist,
        album: imported.album,
        spotifyUri: imported.uri,
        spotifyMatchPending: true,
        inLibrary: false,
      );
      existingByKey[textKey] = id;
      if (imported.uri != null) existingByKey[imported.uri!] = id;
      newTracks.add(track);
      addedIds.add(id);
    }
    if (addedIds.isEmpty) {
      return SpotifyReimportResult(
        added: 0,
        total: fetched.length,
        playlistName: target.name,
      );
    }
    final updated = target.copyWith(
      trackIds: [...target.trackIds, ...addedIds],
    );
    await database.saveTracksAndPlaylists(newTracks, [updated]);
    state.tracks.insertAll(0, newTracks);
    final index = state.playlists.indexWhere(
      (candidate) => candidate.id == target.id,
    );
    if (index >= 0) state.playlists[index] = updated;
    notify();
    return SpotifyReimportResult(
      added: addedIds.length,
      total: fetched.length,
      playlistName: target.name,
    );
  }

  Future<void> _followArtists(SpotifyImportResult result) async {
    final names = <String>{
      for (final album in result.albums) ..._splitArtists(album.artist),
      for (final artist in result.artists) artist.name,
    };
    if (names.isEmpty) return;
    final followed = <String>{
      for (final artist in await _followRepository.list())
        artist.name.toLowerCase().trim(),
    };
    final added = <String>{};
    for (final name in names) {
      final clean = name.trim();
      final key = clean.toLowerCase();
      if (clean.isEmpty || key == 'various artists' || followed.contains(key)) {
        continue;
      }
      try {
        await _followRepository.follow(
          'spotify:artist-name:${Uri.encodeComponent(clean)}',
          clean,
        );
        followed.add(key);
        added.add(clean);
      } catch (_) {
        // A follow failure must not abort the rest of the import.
      }
    }
    if (added.isNotEmpty) _wireFollowKeys(added);
  }

  void _wireFollowKeys(Iterable<String> names) {
    _baseFollowKeys ??= state.followedArtistKeys;
    for (final name in names) {
      _importedFollowKeys
        ..add(name)
        ..add(name.toLowerCase().trim());
    }
    final base = _baseFollowKeys!;
    state.followedArtistKeys = () => {...base(), ..._importedFollowKeys};
  }

  static Iterable<String> _splitArtists(String value) => value
      .split(RegExp(r'\s*[,;&]\s*|\s+feat\.?\s+', caseSensitive: false))
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty);

  static String _trackKey(Track track) =>
      track.spotifyUri ?? _textKey(track.title, track.artist);

  static String _textKey(String title, String artist) =>
      '${title.toLowerCase().trim()}|${artist.toLowerCase().trim()}';

  static String _uriId(String uri) {
    final index = uri.lastIndexOf(':');
    final raw = index < 0 ? uri : uri.substring(index + 1);
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  }
}
