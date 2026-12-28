import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/app/app_context.dart';

/// Tracks and persistence helpers shared by several collaborators.
class LibraryStore {
  LibraryStore(this.ctx);

  final AppContext ctx;

  /// Local files and tracks with a page URL can play natively.
  bool isNativePlayable(Track track) =>
      !track.isPendingSpotifyMatch && (track.isLocal || track.pageUrl != null);

  // Legacy shares of matched imports retained their library ID, not the video ID.
  bool needsSharedMatch(Track track) =>
      !track.isLocal &&
      track.pageUrl == null &&
      !track.isPendingSpotifyMatch &&
      (track.id.startsWith('spotify_') ||
          track.id.startsWith('spotify:track:') ||
          ctx.state.playlists.any(
            (p) =>
                p.origin == PlaylistOrigin.friend &&
                p.trackIds.contains(track.id),
          ));

  /// Resolves stored ids to tracks, skipping unknown ones.
  List<Track> lookup(List<String> ids) {
    final byId = {for (final track in ctx.state.tracks) track.id: track};
    return ids.map((id) => byId[id]).whereType<Track>().toList();
  }

  /// Inserts or updates [track] in the in-memory library and persists it.
  ///
  /// Keeps the local file path when the incoming track comes without one.
  Future<void> remember(Track track, {bool addToLibrary = false}) async {
    final state = ctx.state;
    final index = state.tracks.indexWhere((item) => item.id == track.id);
    final existing = index < 0 ? null : state.tracks[index];
    final inLibrary = addToLibrary || (existing ?? track).inLibrary;
    if (track.inLibrary != inLibrary ||
        (track.localPath == null && existing?.localPath != null) ||
        (track.pageUrl == null && existing?.pageUrl != null)) {
      track = track.copyWith(
        pageUrl: track.pageUrl ?? existing?.pageUrl,
        localPath: track.localPath ?? existing?.localPath,
        inLibrary: inLibrary,
      );
    }
    if (index < 0) {
      state.tracks.insert(0, track);
    } else {
      state.tracks[index] = track;
    }
    await ctx.database.saveTrack(track);
  }
}
