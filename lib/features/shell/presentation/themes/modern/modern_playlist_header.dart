import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/fmtracker/presentation/fmtracker_save.dart';
import 'package:aurora_music/features/library/presentation/playlist_download_button.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_photo_menu.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_actions.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/playlist_color.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Side of the square cover in the playlist header.
const modernPlaylistCoverSize = 200.0;

/// Cover, title, description, summary and actions of a playlist, album or the
/// liked songs. [playlist] is only set for playlists.
class ModernPlaylistHeader extends StatelessWidget {
  const ModernPlaylistHeader({
    super.key,
    required this.data,
    required this.playlist,
    required this.title,
    required this.kind,
    required this.tracks,
    required this.visible,
    required this.filtered,
    required this.onShowTools,
    required this.cover,
  });

  final LibraryPageData data;
  final MusicPlaylist? playlist;
  final String title;

  /// Line above the title: what this is and where it came from.
  final String kind;
  final List<Track> tracks;

  /// Tracks left by the search, filter and sort tools; what gets played.
  final List<Track> visible;
  final bool filtered;
  final VoidCallback onShowTools;
  final Widget cover;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final c = data.controller;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final description = playlist?.description ?? '';
    final counts = tracks.isEmpty
        ? 'Sin canciones todavía.'
        : '${tracks.length} canciones, ${totalDurationLabel(tracks)}.';
    final summary = description.isEmpty
        ? counts
        : '${_asSentence(description)} $counts';
    final tint = playlist == null ? pal.like : playlistColor(playlist!);
    final coverBox = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: tint.withValues(alpha: .3),
            blurRadius: 56,
            offset: const Offset(0, 24),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox.square(
          dimension: modernPlaylistCoverSize,
          child: cover,
        ),
      ),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(kind, style: Cristal.ui(13, weight: 500, color: pal.text2)),
        const SizedBox(height: 10),
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Cristal.ui(
            narrow ? 36 : 56,
            weight: 800,
            color: pal.text,
            tracking: -.035,
            height: 1,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          summary,
          style: Cristal.ui(15, weight: 500, color: pal.text2, height: 1.4),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ModernOutlineButton(
              label: filtered ? 'Reproducir vista' : 'Reproducir',
              icon: Icons.play_arrow,
              primary: true,
              height: 48,
              onPressed: visible.isEmpty ? null : () => playAll(c, visible),
            ),
            ModernOutlineButton(
              label: 'Aleatorio',
              icon: Icons.shuffle,
              iconOnly: true,
              height: 48,
              onPressed: visible.isEmpty
                  ? null
                  : () => playShuffled(c, visible),
            ),
            PlaylistDownloadButton(
              controller: c,
              playlistId:
                  playlist?.id ??
                  (data.likesSelected
                      ? 'likes'
                      : 'album:$title:${tracks.firstOrNull?.artist}'),
              tracks: tracks,
              modern: true,
            ),
            if (playlist != null) _SendButton(data: data, playlist: playlist!),
            _MoreMenu(
              data: data,
              playlist: playlist,
              tracks: tracks,
              onShowTools: onShowTools,
            ),
          ],
        ),
      ],
    );
    final content = narrow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [coverBox, const SizedBox(height: 16), info],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              coverBox,
              const SizedBox(width: 28),
              Expanded(child: info),
            ],
          );
    // Soft glow of the cover color behind the header only.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -40,
          top: -60,
          width: narrow ? 360 : 760,
          height: 380,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    tint.withValues(alpha: .28),
                    tint.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 4), child: content),
      ],
    );
  }
}

/// The shared "send to a friend" button sized like the header buttons.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.data, required this.playlist});

  final LibraryPageData data;
  final MusicPlaylist playlist;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return OutlinedButtonTheme(
      data: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          foregroundColor: pal.text,
          backgroundColor: Colors.transparent,
          side: BorderSide(color: pal.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: Cristal.ui(15, weight: 700, color: pal.text),
        ),
      ),
      child: PlaylistSendButton(
        controller: data.controller,
        playlist: playlist,
      ),
    );
  }
}

/// [text] ending in punctuation, so the track count can follow it.
String _asSentence(String text) =>
    RegExp(r'[.!?…]$').hasMatch(text) ? text : '$text.';

enum _MoreAction {
  fmtracker,
  tools,
  queue,
  jam,
  photo,
  removePhoto,
  rename,
  describe,
  removeDescription,
  delete,
}

class _MoreMenu extends StatelessWidget {
  const _MoreMenu({
    required this.data,
    required this.playlist,
    required this.tracks,
    required this.onShowTools,
  });

  final LibraryPageData data;
  final MusicPlaylist? playlist;
  final List<Track> tracks;
  final VoidCallback onShowTools;

  Future<void> _run(BuildContext context, _MoreAction action) async {
    final c = data.controller;
    final p = playlist;
    switch (action) {
      case _MoreAction.fmtracker:
        final fm = c.fmtracker;
        if (p != null && fm != null) {
          await showFmTrackerPlaylist(
            context,
            fm,
            p.name,
            playlistTracksOf(c, p),
          );
        }
      case _MoreAction.tools:
        onShowTools();
      case _MoreAction.jam:
        final actions = TrackActions(context, c);
        actions.activeJam != null
            ? actions.addToJam(tracks)
            : actions.startJam(tracks);
      case _MoreAction.queue:
        await TrackActions(context, c).addAllToQueue(tracks);
      case _MoreAction.photo:
        if (p != null) await changePlaylistPhoto(context, c, p);
      case _MoreAction.removePhoto:
        if (p != null) await c.setPlaylistPhoto(p, null);
      case _MoreAction.rename:
        if (p == null) return;
        final name = await data.askText(
          'Renombrar lista',
          'Nombre',
          initial: p.name,
        );
        if (name != null) c.renamePlaylist(p, name);
      case _MoreAction.describe:
        if (p == null) return;
        final text = await data.askText(
          'Descripción de la lista',
          'Descripción',
          initial: p.description ?? '',
        );
        if (text != null) await c.setPlaylistDescription(p, text);
      case _MoreAction.removeDescription:
        if (p != null) await c.setPlaylistDescription(p, '');
      case _MoreAction.delete:
        if (p == null) return;
        final ok = await data.confirm(
          'Eliminar lista',
          'Se eliminará «${p.name}». Tus archivos permanecerán en la biblioteca.',
        );
        if (ok) {
          c.deletePlaylist(p);
          data.onClearSelection();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = playlist;
    final actions = TrackActions(context, data.controller);
    final inJam = actions.activeJam != null;
    final offersJam = inJam || TrackActionsScope.maybeOf(context) != null;
    return PopupMenuButton<_MoreAction>(
      tooltip: 'Más opciones: añadir foto, editar, eliminar lista',
      onSelected: (a) => _run(context, a),
      itemBuilder: (_) => [
        if (tracks.isNotEmpty) ...[
          const PopupMenuItem(
            value: _MoreAction.tools,
            child: Text('Buscar y ordenar'),
          ),
          const PopupMenuItem(
            value: _MoreAction.queue,
            child: Text('Añadir todo a la cola'),
          ),
          if (offersJam)
            PopupMenuItem(
              value: _MoreAction.jam,
              enabled: actions.jamBlockedReason == null,
              child: Text(
                inJam ? 'Añadir todo a la Jam' : 'Iniciar una Jam con esto',
              ),
            ),
        ],
        if (p != null) ...[
          if (data.controller.fmtracker != null && p.trackIds.isNotEmpty)
            const PopupMenuItem(
              value: _MoreAction.fmtracker,
              child: Text('Enviar a FMTracker'),
            ),
          const PopupMenuItem(
            key: ValueKey('data.playlist-change-photo'),
            value: _MoreAction.photo,
            child: Text('Cambiar foto'),
          ),
          if (p.photoPath != null)
            const PopupMenuItem(
              key: ValueKey('data.playlist-remove-photo'),
              value: _MoreAction.removePhoto,
              child: Text('Quitar foto'),
            ),
          const PopupMenuItem(
            value: _MoreAction.rename,
            child: Text('Renombrar'),
          ),
          const PopupMenuItem(
            value: _MoreAction.describe,
            child: Text('Editar descripción'),
          ),
          if ((p.description ?? '').isNotEmpty)
            const PopupMenuItem(
              value: _MoreAction.removeDescription,
              child: Text('Quitar descripción'),
            ),
          const PopupMenuItem(
            value: _MoreAction.delete,
            child: Text('Eliminar'),
          ),
        ],
      ],
      // Borderless, as on the board.
      child: SizedBox.square(
        dimension: 48,
        child: Icon(
          Icons.more_horiz,
          size: 20,
          color: Cristal.of(context).text2,
        ),
      ),
    );
  }
}
