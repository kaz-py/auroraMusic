import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/domain/library_collections.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_cassettes.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_crate.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_view_mode.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_actions.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_grid.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_news.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_toolbar.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_playlist_detail.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/shell_sheets.dart';

/// Room under the content for the floating player capsule.
const _capsuleClearance = kModernPlayerClearance;

/// Modern library page: title and actions, toolbar and the playlist grid; or
/// the detail of the selected playlist / liked songs.
class ModernLibraryPage extends StatefulWidget {
  const ModernLibraryPage({super.key, required this.data});

  final LibraryPageData data;

  @override
  State<ModernLibraryPage> createState() => _ModernLibraryPageState();
}

class _ModernLibraryPageState extends State<ModernLibraryPage> {
  String _query = '';
  ModernLibraryFilter _filter = ModernLibraryFilter.all;
  ModernLibrarySort _sort = ModernLibrarySort.recent;

  /// Album whose detail is open; albums are not part of the shell selection.
  String? _openAlbum;

  @override
  void initState() {
    super.initState();
    loadPlaylistViewMode(widget.data.controller.preferences);
  }

  List<MusicPlaylist> _visible() {
    final q = _query.trim().toLowerCase();
    final c = widget.data.controller;
    final local = {
      for (final t in c.tracks)
        if (t.isLocal) t.id,
    };
    final list = c.playlists
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .where(
          (p) =>
              _filter != ModernLibraryFilter.downloaded ||
              p.trackIds.any(local.contains),
        )
        .toList();
    int byName(MusicPlaylist a, MusicPlaylist b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return switch (_sort) {
      ModernLibrarySort.recent => list.reversed.toList(),
      ModernLibrarySort.az => list..sort(byName),
      ModernLibrarySort.za => (list..sort(byName)).reversed.toList(),
    };
  }

  List<LibraryAlbum> _albums() {
    final c = widget.data.controller;
    return libraryAlbums(
      tracks: c.tracks,
      favoriteIds: c.favoriteIds,
      playlists: c.playlists,
      includePlaylistOnly: _filter != ModernLibraryFilter.all,
    );
  }

  List<LibraryAlbum> _visibleAlbums() {
    if (_filter == ModernLibraryFilter.lists) return const [];
    final q = _query.trim().toLowerCase();
    final list = _albums()
        .where(
          (a) =>
              q.isEmpty ||
              a.title.toLowerCase().contains(q) ||
              a.artist.toLowerCase().contains(q),
        )
        .where(
          (a) =>
              _filter != ModernLibraryFilter.downloaded ||
              a.tracks.any((t) => t.isLocal),
        )
        .toList();
    int byTitle(LibraryAlbum a, LibraryAlbum b) =>
        a.title.toLowerCase().compareTo(b.title.toLowerCase());
    // Library tracks are newest first, so "recent" needs no sorting.
    return switch (_sort) {
      ModernLibrarySort.recent => list,
      ModernLibrarySort.az => list..sort(byTitle),
      ModernLibrarySort.za => (list..sort(byTitle)).reversed.toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final side = MediaQuery.sizeOf(context).width >= 700 ? 48.0 : 16.0;
    final padding = EdgeInsets.fromLTRB(side, 24, side, _capsuleClearance);
    if (data.playlist != null || data.likesSelected) {
      return ModernPlaylistDetail(data: data, padding: padding);
    }
    final album = _openAlbum == null
        ? null
        : _albums().where((a) => a.key == _openAlbum).firstOrNull;
    if (album != null) {
      return ModernPlaylistDetail(
        data: data,
        padding: padding,
        album: album,
        onBack: () => setState(() => _openAlbum = null),
      );
    }
    final pal = Cristal.of(context);
    return ListView(
      padding: padding,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              'Biblioteca',
              style: Cristal.ui(
                36,
                weight: 800,
                color: pal.text,
                tracking: -.025,
                height: 1.1,
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ModernOutlineButton(
                  label: 'Crear lista',
                  icon: Icons.add,
                  onPressed: data.onCreatePlaylist,
                ),
                ModernOutlineButton(
                  label: 'Importar por enlace',
                  icon: Icons.link,
                  onPressed: data.controller.busy
                      ? null
                      : () => importPlaylistFlow(context, data.controller),
                ),
                ModernOutlineButton(
                  label: 'Importar de Spotify',
                  icon: Icons.file_upload_outlined,
                  onPressed: data.controller.busy ? null : data.onImportSpotify,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        ModernLibraryToolbar(
          filter: _filter,
          onFilter: (v) => setState(() => _filter = v),
          sort: _sort,
          onQuery: (v) => setState(() => _query = v),
          onSort: (v) => setState(() => _sort = v),
          onMode: (m) => savePlaylistViewMode(data.controller.preferences, m),
        ),
        const SizedBox(height: 20),
        ValueListenableBuilder<PlaylistViewMode>(
          valueListenable: playlistViewMode,
          builder: (context, mode, _) => _body(mode),
        ),
        // Importing files belongs to the downloaded view, which lists them.
        if (_filter == ModernLibraryFilter.downloaded) ...[
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: ModernOutlineButton(
              label: 'Importar archivos de audio',
              icon: Icons.create_new_folder_outlined,
              onPressed: data.controller.ready
                  ? data.controller.importFiles
                  : null,
            ),
          ),
        ],
        ModernLibraryNews(data: data),
      ],
    );
  }

  Widget _body(PlaylistViewMode mode) {
    final data = widget.data;
    final albumsOnly = _filter == ModernLibraryFilter.albums;
    final visible = albumsOnly ? const <MusicPlaylist>[] : _visible();
    final showLikes = switch (_filter) {
      ModernLibraryFilter.all => true,
      ModernLibraryFilter.lists || ModernLibraryFilter.albums => false,
      ModernLibraryFilter.downloaded => favoriteTracks(
        data.controller,
      ).any((t) => t.isLocal),
    };
    final showCreate =
        _filter == ModernLibraryFilter.all ||
        _filter == ModernLibraryFilter.lists;
    // Crate and cassettes are views of playlists only.
    if (mode == PlaylistViewMode.normal || albumsOnly) {
      return ModernLibraryGrid(
        data: data,
        playlists: visible,
        albums: _visibleAlbums(),
        onOpenAlbum: (a) => setState(() => _openAlbum = a.key),
        showLikes: showLikes,
        showCreate: showCreate,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showLikes) ...[
          ModernLikesCard(data: data, width: 460),
          const SizedBox(height: 20),
        ],
        if (mode == PlaylistViewMode.cassettes)
          PlaylistCassettes(
            controller: data.controller,
            playlists: visible,
            onOpen: data.onSelectPlaylist,
          )
        else
          PlaylistCrate(
            controller: data.controller,
            playlists: visible,
            onOpen: data.onSelectPlaylist,
          ),
      ],
    );
  }
}
