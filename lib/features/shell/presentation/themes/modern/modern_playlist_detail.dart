import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/widgets/playlist_cover.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_photo_menu.dart';
import 'package:aurora_music/features/library/domain/library_collections.dart';
import 'package:aurora_music/features/library/presentation/playlist_detail_tools.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_view_mode.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_actions.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_labels.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_playlist_header.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_playlist_tools.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_track_row.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/shell_empty_state.dart';

/// Detail of a playlist, an album or the liked songs: header, actions and the
/// table of tracks.
class ModernPlaylistDetail extends StatefulWidget {
  const ModernPlaylistDetail({
    super.key,
    required this.data,
    required this.padding,
    this.album,
    this.onBack,
  });

  final LibraryPageData data;
  final EdgeInsets padding;

  /// When set, shows this album instead of the selection of [data].
  final LibraryAlbum? album;
  final VoidCallback? onBack;

  @override
  State<ModernPlaylistDetail> createState() => _ModernPlaylistDetailState();
}

class _ModernPlaylistDetailState extends State<ModernPlaylistDetail> {
  bool _tools = false;
  String _query = '';
  String? _artist;
  PlaylistSort _sort = PlaylistSort.original;

  void _closeTools() => setState(() {
    _tools = false;
    _query = '';
    _artist = null;
    _sort = PlaylistSort.original;
  });

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final c = data.controller;
    final album = widget.album;
    final likes = album == null && data.likesSelected;
    final current = likes || album != null
        ? null
        : c.playlists.where((p) => p.id == data.playlist!.id).firstOrNull;
    if (!likes && album == null && current == null) {
      return const ShellEmptyState(
        icon: Icons.queue_music,
        title: 'Esta lista ya no existe',
        message: 'Selecciona otra lista de tu biblioteca.',
      );
    }
    final items =
        album?.tracks ??
        (likes ? favoriteTracks(c) : playlistTracksOf(c, current!));
    // The chosen artist may vanish after removing tracks.
    final artist = playlistArtists(items).contains(_artist) ? _artist : null;
    final visible = filterPlaylistTracks(
      items,
      query: _query,
      artist: artist,
      sort: _sort,
    );
    final plain =
        _query.isEmpty && artist == null && _sort == PlaylistSort.original;
    final reorderable = current != null && plain && items.isNotEmpty;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wide layouts go back with the top bar arrows; albums are local to
        // this page, so they always need their own way out.
        if (!wide || album != null) ...[
          ModernChip(
            label: 'Todas las listas',
            icon: Icons.arrow_back,
            onTap: widget.onBack ?? data.onClearSelection,
          ),
          const SizedBox(height: 20),
        ],
        ModernPlaylistHeader(
          data: data,
          playlist: current,
          title: album?.title ?? current?.name ?? 'Me gusta',
          kind: album != null
              ? modernAlbumSubtitle(album)
              : modernPlaylistKind(current),
          tracks: items,
          visible: visible,
          filtered: !plain,
          onShowTools: () => setState(() => _tools = true),
          cover: album != null
              ? Artwork(
                  track: album.tracks.first,
                  artworkContext: ArtworkContext.card,
                  size: modernPlaylistCoverSize,
                  radius: 0,
                )
              : likes
              ? const _LikesCover()
              : PlaylistPhotoMenu(
                  controller: c,
                  playlist: current!,
                  child: _PlaylistCover(playlist: current, controller: c),
                ),
        ),
        const SizedBox(height: 20),
        if (_tools) ...[
          ModernPlaylistTools(
            tracks: items,
            artist: artist,
            sort: _sort,
            onQuery: (v) => setState(() => _query = v),
            onArtist: (v) => setState(() => _artist = v),
            onSort: (v) => setState(() => _sort = v),
            onClose: _closeTools,
          ),
          const SizedBox(height: 20),
        ],
        if (visible.isNotEmpty && wide) ...[
          const _TableHead(),
          const SizedBox(height: 4),
        ],
      ],
    );

    Widget row(int i) => Padding(
      key: ValueKey('${current?.id}-${visible[i].id}'),
      padding: const EdgeInsets.only(bottom: 4),
      child: ModernTrackRow(
        controller: c,
        track: visible[i],
        items: visible,
        playlist: current,
        index: i + 1,
        dragIndex: reorderable ? i : null,
        style: ModernTrackRowStyle.list,
        onSelectMatch: data.onSelectMatch,
      ),
    );

    if (reorderable) {
      return ReorderableListView.builder(
        padding: widget.padding,
        buildDefaultDragHandles: false,
        header: head,
        itemCount: visible.length,
        onReorder: (from, to) => c.reorderPlaylist(current, from, to),
        itemBuilder: (_, i) => row(i),
      );
    }
    return ListView(
      padding: widget.padding,
      children: [
        head,
        if (items.isEmpty)
          SizedBox(
            height: 280,
            child: ShellEmptyState(
              icon: likes ? Icons.favorite_border : Icons.playlist_add,
              title: likes
                  ? 'Aún no hay canciones que te gusten'
                  : 'Esta lista está esperando música',
              message: likes
                  ? 'Marca una canción con Me gusta para verla aquí.'
                  : 'Añade canciones desde el menú de cualquier resultado o canción.',
            ),
          )
        else if (visible.isEmpty)
          const SizedBox(
            height: 200,
            child: Center(child: Text('Ninguna canción coincide')),
          )
        else
          for (var i = 0; i < visible.length; i++) row(i),
      ],
    );
  }
}

class _PlaylistCover extends StatelessWidget {
  const _PlaylistCover({required this.playlist, required this.controller});

  final MusicPlaylist playlist;
  final AppController controller;

  @override
  Widget build(BuildContext context) => PlaylistCover(
    playlist: playlist,
    tracks: playlistCoverTracks(controller, playlist),
    size: modernPlaylistCoverSize,
  );
}

class _LikesCover extends StatelessWidget {
  const _LikesCover();

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return Container(
      width: modernPlaylistCoverSize,
      height: modernPlaylistCoverSize,
      color: pal.like,
      child: Icon(Icons.favorite, size: 88, color: pal.canvas),
    );
  }
}

class _TableHead extends StatelessWidget {
  const _TableHead();

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final style = Cristal.ui(13, weight: 600, color: pal.text3);
    return Container(
      // The extra pixel matches the border of the rows.
      padding: const EdgeInsets.fromLTRB(13, 0, 13, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: pal.border)),
      ),
      child: Row(
        children: [
          SizedBox(width: 32, child: Text('Nº', style: style)),
          const SizedBox(width: 12 + 40 + 12),
          Expanded(flex: 16, child: Text('Título', style: style)),
          const SizedBox(width: 12),
          Expanded(flex: 10, child: Text('Álbum', style: style)),
          SizedBox(
            width: 124,
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text('Formato', style: style),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 56,
            child: Text('Duración', textAlign: TextAlign.end, style: style),
          ),
          // Menu button column of the rows.
          const SizedBox(width: 12 + 40),
        ],
      ),
    );
  }
}
