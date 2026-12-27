import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/widgets/artist_text.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/aurora_states.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Song row shared by search results and library lists. Builds the contextual
/// menu extras (Spotify match, download, reorder, removal) and renders it with
/// the active theme.
class ShellTrackTile extends StatelessWidget {
  const ShellTrackTile({
    super.key,
    required this.controller,
    required this.track,
    required this.items,
    this.playlist,
    this.searchResult = false,
    required this.onSelectMatch,
  });

  final AppController controller;
  final Track track;
  final List<Track> items;
  final MusicPlaylist? playlist;
  final bool searchResult;

  /// Opens the manual YouTube match dialog for a pending Spotify track.
  final ValueChanged<Track> onSelectMatch;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = track;
    final active = c.currentTrack?.id == t.id;
    final playlistIndex = playlist?.trackIds.indexOf(t.id) ?? -1;
    final extras = <TrackMenuExtra>[
      if (t.isPendingSpotifyMatch)
        (label: 'Elegir coincidencia de YouTube', run: () => onSelectMatch(t)),
      if (c.canDownloadTrack(t))
        (label: 'Descargar audio', run: () => c.downloadTrack(t)),
      if (playlist != null && playlistIndex > 0)
        (
          label: 'Subir en la lista',
          run: () =>
              c.reorderPlaylist(playlist!, playlistIndex, playlistIndex - 1),
        ),
      if (playlist != null && playlistIndex < playlist!.trackIds.length - 1)
        (
          label: 'Bajar en la lista',
          run: () =>
              c.reorderPlaylist(playlist!, playlistIndex, playlistIndex + 2),
        ),
      if (playlist != null)
        (
          label: 'Quitar de esta lista',
          run: () => c.removeFromPlaylist(playlist!, t),
        ),
    ];
    return TrackActionsRegion(
      controller: c,
      track: t,
      extras: extras,
      builder: (context, hot) {
        final tile = ListTile(
          shape: isSlush(context)
              ? RoundedRectangleBorder(
                  side: active
                      ? context.slush.border
                      : context.slush.borderSoft,
                  borderRadius: BorderRadius.circular(SlushRadius.r16),
                )
              : active
              ? auroraSelectedShape(context)
              : RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          selectedTileColor: isSlush(context) ? Slush.mint : null,
          selectedColor: isSlush(context) ? Slush.ink : null,
          selected: active,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 4,
          ),
          leading: Artwork(
            track: t,
            artworkContext: ArtworkContext.thumbnail,
            radius: 8,
          ),
          title: Text(
            t.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          subtitle: ArtistText(
            t.artist,
            onOpen: c.openArtist,
            inline: true,
            label: t.isPendingSpotifyMatch
                ? '${t.artist} · Elige una coincidencia de YouTube'
                : '${t.artist}${t.isLocal ? ' · Disponible sin conexión' : ''}',
          ),
          onTap: t.isPendingSpotifyMatch
              ? () => onSelectMatch(t)
              : () =>
                    c.playTrack(t, context: items, replaceQueue: !searchResult),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (MediaQuery.sizeOf(context).width >= 700)
                isSlush(context)
                    ? SlushPill(
                        formatTrackDuration(t.duration),
                        color: Slush.lilac,
                      )
                    : Text(
                        formatTrackDuration(t.duration),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
              IconButtonTheme(
                data: isSlush(context) && active
                    ? IconButtonThemeData(
                        style: IconButton.styleFrom(foregroundColor: Slush.ink),
                      )
                    : IconButtonTheme.of(context),
                child: TrackMenuButton(
                  controller: c,
                  track: t,
                  extras: extras,
                  quickAdd: true,
                  quickAddVisible: hot,
                ),
              ),
            ],
          ),
        );
        return isSlush(context)
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: tile,
              )
            : tile;
      },
    );
  }
}

/// `mm:ss` duration label, clamped at zero.
String formatTrackDuration(Duration value) {
  final seconds = math.max(0, value.inSeconds);
  final minutes = seconds ~/ 60;
  return '${minutes.toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}
