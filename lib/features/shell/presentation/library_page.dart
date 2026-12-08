import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/slush_pages.dart';
import 'package:aurora_music/shared/widgets/follow_widgets.dart';
import 'package:aurora_music/features/library/presentation/playlist_detail_tools.dart';
import 'package:aurora_music/features/library/presentation/playlist_shelf.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_cover.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_photo_menu.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_view_mode.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';
import 'package:aurora_music/shared/widgets/shell_callbacks.dart';
import 'package:aurora_music/shared/widgets/shell_empty_state.dart';
import 'package:aurora_music/shared/widgets/shell_page_layout.dart';
import 'package:aurora_music/shared/widgets/shell_track_tile.dart';

/// Library section: either the list of playlists and likes, or the detail of
/// the selected playlist / liked songs.
class ShellLibraryPage extends StatelessWidget {
  const ShellLibraryPage({
    super.key,
    required this.controller,
    required this.followService,
    required this.playlist,
    required this.likesSelected,
    required this.onClearSelection,
    required this.onSelectLikes,
    required this.onSelectPlaylist,
    required this.onImportSpotify,
    required this.onCreatePlaylist,
    required this.onOpenEntry,
    required this.askText,
    required this.confirm,
    required this.onSelectMatch,
  });

  final AppController controller;
  final FollowService followService;
  final MusicPlaylist? playlist;
  final bool likesSelected;
  final VoidCallback onClearSelection;
  final VoidCallback onSelectLikes;
  final ValueChanged<MusicPlaylist> onSelectPlaylist;
  final VoidCallback onImportSpotify;
  final VoidCallback onCreatePlaylist;
  final ValueChanged<SearchEntry> onOpenEntry;
  final ShellAskText askText;
  final ShellConfirm confirm;
  final ValueChanged<Track> onSelectMatch;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (playlist != null || likesSelected) {
      return _detail(context, c);
    }
    final column = Column(
      children: [
        if (!isSlush(context))
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Tu biblioteca',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.symmetric(
              horizontal: shellPagePadding(context),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: c.busy ? null : onImportSpotify,
                      icon: const Icon(Icons.library_add_outlined),
                      label: const Text('Importar de Spotify'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onCreatePlaylist,
                      icon: const Icon(Icons.add),
                      label: const Text('Crear lista'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (isSlush(context)) ...[
                SlushLikesCard(
                  count: c.favoriteIds.length,
                  onTap: onSelectLikes,
                ),
                const SizedBox(height: 18),
              ] else
                ListTile(
                  leading: const Icon(Icons.favorite),
                  title: const Text('Me gusta'),
                  subtitle: Text('${c.favoriteIds.length} canciones'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onSelectLikes,
                ),
              FollowedArtistsSection(
                showArtists: false,
                service: followService,
                onOpenArtist: (_) {},
                onOpenRelease: (release) => onOpenEntry(release.entry),
              ),
              if (c.playlists.isEmpty)
                const ShellEmptyState(
                  icon: Icons.queue_music,
                  title: 'Una lista para cada momento',
                  message: 'Crea una lista y reúne tus canciones favoritas.',
                ),
              if (c.playlists.isNotEmpty)
                PlaylistShelf(controller: c, onOpen: onSelectPlaylist),
              FollowedArtistsSection(
                showNews: false,
                service: followService,
                onOpenArtist: (artist) => onOpenEntry(
                  SearchEntry(
                    kind: SearchKind.artists,
                    browseId: artist.browseId,
                    title: artist.name,
                    artworkUrl: artist.imageUrl,
                  ),
                ),
                onOpenRelease: (release) => onOpenEntry(release.entry),
              ),
            ],
          ),
        ),
      ],
    );
    return shellScrollIfShort(context, column);
  }

  Widget _detail(BuildContext context, AppController c) {
    final current = likesSelected
        ? null
        : c.playlists.where((item) => item.id == playlist!.id).firstOrNull;
    if (!likesSelected && current == null) {
      return const ShellEmptyState(
        icon: Icons.queue_music,
        title: 'Esta lista ya no existe',
        message: 'Selecciona otra lista de tu biblioteca.',
      );
    }
    final items = likesSelected
        ? c.tracks.where((track) => c.favoriteIds.contains(track.id)).toList()
        : current!.trackIds
              .map(
                (id) => c.tracks.where((track) => track.id == id).firstOrNull,
              )
              .whereType<Track>()
              .toList();
    final header = Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton.icon(
            onPressed: onClearSelection,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Todas las listas'),
          ),
          if (likesSelected)
            Text('Me gusta', style: Theme.of(context).textTheme.titleMedium),
          if (items.isNotEmpty) TrackBatchButtons(controller: c, tracks: items),
          if (current != null) ...[
            PlaylistPhotoMenu(
              controller: c,
              playlist: current,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: PlaylistCover(
                      playlist: current,
                      tracks: playlistCoverTracks(c, current),
                      size: 72,
                    ),
                  ),
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Tooltip(
                      message: 'Cambiar foto',
                      child: GestureDetector(
                        key: const ValueKey('playlist-cover-camera'),
                        onTap: () => changePlaylistPhoto(context, c, current),
                        child: const CircleAvatar(
                          radius: 12,
                          backgroundColor: Colors.black54,
                          child: Icon(
                            Icons.photo_camera,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              key: const ValueKey('playlist-change-photo'),
              onPressed: () => changePlaylistPhoto(context, c, current),
              icon: const Icon(Icons.photo_outlined),
              label: const Text('Cambiar foto'),
            ),
            if (current.photoPath != null)
              TextButton(
                key: const ValueKey('playlist-remove-photo'),
                onPressed: () => c.setPlaylistPhoto(current, null),
                child: const Text('Quitar foto'),
              ),
            PlaylistSendButton(controller: c, playlist: current),
            OutlinedButton(
              onPressed: () async {
                final name = await askText(
                  'Renombrar lista',
                  'Nombre',
                  initial: current.name,
                );
                if (name != null) c.renamePlaylist(current, name);
              },
              child: const Text('Renombrar'),
            ),
            TextButton(
              onPressed: () async {
                if (await confirm(
                  'Eliminar lista',
                  'Se eliminará «${current.name}». Tus archivos permanecerán en la biblioteca.',
                )) {
                  c.deletePlaylist(current);
                  onClearSelection();
                }
              },
              child: const Text('Eliminar'),
            ),
          ],
        ],
      ),
    );
    if (items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          header,
          SizedBox(
            height: 320,
            child: ShellEmptyState(
              icon: likesSelected ? Icons.favorite_border : Icons.playlist_add,
              title: likesSelected
                  ? 'Aún no hay canciones que te gusten'
                  : 'Esta lista está esperando música',
              message: likesSelected
                  ? 'Marca una canción con Me gusta para verla aquí.'
                  : 'Añade canciones desde el menú de cualquier resultado o canción.',
            ),
          ),
        ],
      );
    }
    return PlaylistDetailTools(
      tracks: items,
      onPlay: (v) => c.playTrack(v.first, context: v),
      header: header,
      builder: (v, canReorder) => current == null || !canReorder
          ? ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: v.length + 1,
              itemBuilder: (_, i) => i == 0
                  ? header
                  : ShellTrackTile(
                      key: ValueKey('${current?.id}-${v[i - 1].id}'),
                      controller: c,
                      track: v[i - 1],
                      items: v,
                      playlist: current,
                      onSelectMatch: onSelectMatch,
                    ),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              header: header,
              itemCount: v.length,
              onReorder: (oldIndex, newIndex) =>
                  c.reorderPlaylist(current, oldIndex, newIndex),
              itemBuilder: (_, i) => ShellTrackTile(
                key: ValueKey('${current.id}-${v[i].id}'),
                controller: c,
                track: v[i],
                items: v,
                playlist: current,
                onSelectMatch: onSelectMatch,
              ),
            ),
    );
  }
}
