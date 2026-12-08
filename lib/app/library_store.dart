import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/app/app_context.dart';

/// Tracks and persistence helpers shared by several collaborators.
class LibraryStore {
  LibraryStore(this.ctx);

  final AppContext ctx;

  /// Local files and tracks with a page URL can play natively.
  bool isNativePlayable(Track track) =>
      !track.isPendingSpotifyMatch && (track.isLocal || track.pageUrl != null);

  /// Resolves stored ids to tracks, skipping unknown ones.
  List<Track> lookup(List<String> ids) {
    final byId = {for (final track in ctx.state.tracks) track.id: track};
    return ids.map((id) => byId[id]).whereType<Track>().toList();
  }

  /// Inserts or updates [track] in the in-memory library and persists it.
  ///
  /// Keeps the local file path when the incoming track comes without one.
  Future<void> remember(Track track) async {
    final state = ctx.state;
    final index = state.tracks.indexWhere((item) => item.id == track.id);
    if (index >= 0 &&
        track.localPath == null &&
        state.tracks[index].localPath != null) {
      track = track.copyWith(localPath: state.tracks[index].localPath);
    }
    if (index < 0) {
      state.tracks.insert(0, track);
    } else {
      state.tracks[index] = track;
    }
    await ctx.database.saveTrack(track);
  }
}
