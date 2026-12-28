import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/account/presentation/avatar_image.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';

/// Playlists and their cover photos.
class PlaylistCoordinator {
  PlaylistCoordinator(this.ctx, this.library);

  final AppContext ctx;
  final LibraryStore library;

  AppState get state => ctx.state;

  Future<void> createPlaylist(String name) async {
    if (name.trim().isEmpty) return;
    final playlist = MusicPlaylist(
      id: 'list_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
    );
    await ctx.database.savePlaylist(playlist);
    state.playlists.add(playlist);
    ctx.notify();
  }

  /// Local copy of a playlist shared by a friend.
  Future<void> savePlaylistCopy(String name, List<Track> shared) async {
    final id = 'list_${DateTime.now().microsecondsSinceEpoch}';
    for (final t in shared) {
      final existing = state.tracks.where((x) => x.id == t.id).firstOrNull;
      if (existing == null) {
        await library.remember(t.copyWith(inLibrary: false));
      } else if (!existing.isLocal &&
          existing.pageUrl == null &&
          t.pageUrl != null) {
        await library.remember(
          existing.copyWith(pageUrl: t.pageUrl, spotifyMatchPending: false),
        );
      }
    }
    final playlist = MusicPlaylist(
      id: id,
      name: name.trim().isEmpty ? 'Playlist de un amigo' : name.trim(),
      trackIds: [for (final t in shared) t.id],
      origin: PlaylistOrigin.friend,
    );
    await ctx.database.savePlaylist(playlist);
    state.playlists.add(playlist);
    ctx.notify();
  }

  Future<void> renamePlaylist(MusicPlaylist playlist, String name) async {
    if (name.trim().isEmpty) return;
    playlist = latestPlaylist(playlist);
    await replacePlaylist(playlist.copyWith(name: name.trim()));
  }

  /// An empty [description] removes it.
  Future<void> setPlaylistDescription(
    MusicPlaylist playlist,
    String description,
  ) async {
    final text = description.trim();
    final latest = latestPlaylist(playlist);
    if (text == (latest.description ?? '')) return;
    await replacePlaylist(latest.copyWith(description: text));
  }

  Future<void> deletePlaylist(MusicPlaylist playlist) async {
    await ctx.database.deletePlaylist(playlist.id);
    state.playlists.removeWhere((item) => item.id == playlist.id);
    await setPlaylistPhotoPath(playlist.id, null);
    ctx.notify();
  }

  /// Playlist photos: id -> path in preferences (without migrating the table,
  /// and renaming/reordering does not lose it because [replacePlaylist]
  /// re-injects it).
  void loadPhotos() {
    try {
      final raw = ctx.preferences.getString('playlistPhotos');
      state.playlistPhotos = raw == null
          ? {}
          : (jsonDecode(raw) as Map).cast<String, String>();
    } catch (_) {
      state.playlistPhotos = {};
    }
    final ids = state.playlists.map((item) => item.id).toSet();
    state.playlistPhotos.removeWhere(
      (id, path) => !ids.contains(id) || !File(path).existsSync(),
    );
    state.playlists = [
      for (final item in state.playlists)
        item.withPhoto(state.playlistPhotos[item.id]),
    ];
  }

  Future<void> setPlaylistPhotoPath(String id, String? path) async {
    final old = state.playlistPhotos[id];
    if (path == null) {
      state.playlistPhotos.remove(id);
    } else {
      state.playlistPhotos[id] = path;
    }
    if (old != null && old != path) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
    try {
      await ctx.preferences.setString(
        'playlistPhotos',
        jsonEncode(state.playlistPhotos),
      );
    } catch (_) {}
    final index = state.playlists.indexWhere((item) => item.id == id);
    if (index >= 0) {
      state.playlists[index] = state.playlists[index].withPhoto(path);
    }
  }

  Future<void> setPlaylistPhoto(
    MusicPlaylist playlist,
    Uint8List? bytes,
  ) async {
    String? path;
    if (bytes != null) {
      final dir = Directory(
        p.join(ctx.supportDirectory.path, 'playlist_covers'),
      );
      await dir.create(recursive: true);
      // New name every time: FileImage does not serve the previous photo from
      // cache.
      path = p.join(
        dir.path,
        '${playlist.id}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await File(path).writeAsBytes(bytes, flush: true);
    }
    await setPlaylistPhotoPath(playlist.id, path);
    ctx.notify();
  }

  /// Same as [pickProfileAvatar] but with a larger thumbnail; readable error or
  /// null.
  Future<String?> pickPlaylistPhoto(MusicPlaylist playlist) async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.image);
      final path = result.isEmpty ? null : result.first.path;
      if (path == null) return null;
      final file = File(path);
      if (await file.length() > avatarMaxInputBytes) {
        return 'La imagen pesa más de 8 MB.';
      }
      final bytes = await makeAvatarThumbnail(
        await file.readAsBytes(),
        sizes: const [512, 384, 256],
        maxBytes: 400 * 1024,
      );
      await setPlaylistPhoto(playlist, bytes);
      return null;
    } on AvatarException catch (e) {
      return e.message;
    } catch (_) {
      return 'No se pudo abrir la imagen.';
    }
  }

  Future<void> replacePlaylist(MusicPlaylist playlist) async {
    final index = state.playlists.indexWhere((item) => item.id == playlist.id);
    if (index < 0) return;
    state.playlists[index] = playlist.withPhoto(
      state.playlistPhotos[playlist.id],
    );
    await ctx.database.savePlaylist(playlist);
    ctx.notify();
  }

  MusicPlaylist latestPlaylist(MusicPlaylist playlist) => state.playlists
      .firstWhere((item) => item.id == playlist.id, orElse: () => playlist);

  Future<void> addToPlaylist(MusicPlaylist playlist, Track track) async {
    playlist = latestPlaylist(playlist);
    if (playlist.trackIds.contains(track.id)) return;
    await library.remember(track, addToLibrary: true);
    playlist = latestPlaylist(playlist);
    if (playlist.trackIds.contains(track.id)) return;
    await replacePlaylist(
      playlist.copyWith(trackIds: [...playlist.trackIds, track.id]),
    );
    if (latestPlaylist(playlist).trackIds.contains(track.id)) {
      state.onTrackSaved?.call(track, playlist.name);
    }
  }

  Future<void> removeFromPlaylist(MusicPlaylist playlist, Track track) async {
    playlist = latestPlaylist(playlist);
    await replacePlaylist(
      playlist.copyWith(
        trackIds: playlist.trackIds.where((id) => id != track.id).toList(),
      ),
    );
  }

  Future<void> reorderPlaylist(
    MusicPlaylist playlist,
    int oldIndex,
    int newIndex,
  ) async {
    playlist = latestPlaylist(playlist);
    final ids = List.of(playlist.trackIds);
    if (oldIndex < 0 ||
        oldIndex >= ids.length ||
        newIndex < 0 ||
        newIndex > ids.length) {
      return;
    }
    ids.insert(
      newIndex > oldIndex ? newIndex - 1 : newIndex,
      ids.removeAt(oldIndex),
    );
    await replacePlaylist(playlist.copyWith(trackIds: ids));
  }
}
