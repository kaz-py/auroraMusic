import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/domain/library_collections.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/artist_text.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/shell_track_tile.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Which columns a [ModernTrackRow] shows.
enum ModernTrackRowStyle {
  /// Cover, title and artist, album, duration, menu (search results).
  search,

  /// Number, cover, title and artist, album, format, duration, menu
  /// (playlist detail).
  list,
}

/// Track row of the Modern theme: thin border on hover and when playing, no
/// fill. Keeps the behaviour of [ShellTrackTile] (play, contextual menu).
class ModernTrackRow extends StatefulWidget {
  const ModernTrackRow({
    super.key,
    required this.controller,
    required this.track,
    required this.items,
    required this.onSelectMatch,
    this.style = ModernTrackRowStyle.search,
    this.index,
    this.playlist,
    this.searchResult = false,
    this.dragIndex,
  });

  final AppController controller;
  final Track track;
  final List<Track> items;
  final ValueChanged<Track> onSelectMatch;
  final ModernTrackRowStyle style;

  /// One-based position shown by the [ModernTrackRowStyle.list] style.
  final int? index;
  final MusicPlaylist? playlist;
  final bool searchResult;

  /// Position in the enclosing reorderable list; makes the number cell a drag
  /// handle.
  final int? dragIndex;

  @override
  State<ModernTrackRow> createState() => _ModernTrackRowState();
}

class _ModernTrackRowState extends State<ModernTrackRow> {
  bool _hover = false;

  List<TrackMenuExtra> _extras() {
    final c = widget.controller;
    final t = widget.track;
    final playlist = widget.playlist;
    final at = playlist?.trackIds.indexOf(t.id) ?? -1;
    return [
      if (t.isPendingSpotifyMatch)
        (
          label: 'Elegir coincidencia de YouTube',
          run: () => widget.onSelectMatch(t),
        ),
      if (c.canDownloadTrack(t))
        (label: 'Descargar audio', run: () => c.downloadTrack(t)),
      if (playlist != null && at > 0)
        (
          label: 'Subir en la lista',
          run: () => c.reorderPlaylist(playlist, at, at - 1),
        ),
      if (playlist != null && at < playlist.trackIds.length - 1)
        (
          label: 'Bajar en la lista',
          run: () => c.reorderPlaylist(playlist, at, at + 2),
        ),
      if (playlist != null)
        (
          label: 'Quitar de esta lista',
          run: () => c.removeFromPlaylist(playlist, t),
        ),
    ];
  }

  Widget _numberCell(Cristal pal, bool active) {
    final drag = widget.dragIndex;
    final handle = drag != null && _hover;
    final cell = SizedBox(
      width: 32,
      child: active || handle
          ? Align(
              alignment: Alignment.centerLeft,
              child: Icon(
                handle ? Icons.drag_indicator : Icons.graphic_eq,
                size: 16,
                color: handle ? pal.text2 : pal.accent,
              ),
            )
          : Text(
              '${widget.index ?? ''}',
              style: Cristal.mono(13, color: pal.text3, tracking: 0),
            ),
    );
    if (drag == null) return cell;
    return ReorderableDragStartListener(
      index: drag,
      child: MouseRegion(cursor: SystemMouseCursors.grab, child: cell),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final t = widget.track;
    final pal = Cristal.of(context);
    final active = c.currentTrack?.id == t.id;
    final extras = _extras();
    final list = widget.style == ModernTrackRowStyle.list;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final artSize = list ? 40.0 : 44.0;
    final subtitle = t.isPendingSpotifyMatch
        ? '${t.artist} · Elige una coincidencia de YouTube'
        : t.artist;
    return TrackActionsRegion(
      controller: c,
      track: t,
      extras: extras,
      builder: (context, hot) => MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: t.isPendingSpotifyMatch
              ? () => widget.onSelectMatch(t)
              : () => c.playTrack(
                  t,
                  context: widget.items,
                  replaceQueue: !widget.searchResult,
                ),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: list ? 12 : 8,
              // The list menu button is 48 high: 56 per row, as designed.
              vertical: list ? 3 : 8,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: active
                    ? pal.accent
                    : _hover
                    ? pal.border
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                if (list) ...[
                  _numberCell(pal, active),
                  const SizedBox(width: 12),
                ],
                Artwork(
                  track: t,
                  artworkContext: ArtworkContext.thumbnail,
                  size: artSize,
                  radius: 8,
                ),
                SizedBox(width: list ? 12 : 16),
                Expanded(
                  flex: list ? 16 : 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(
                          15,
                          weight: 700,
                          color: active ? pal.accent : pal.text,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      ArtistText(
                        t.artist,
                        label: subtitle,
                        onOpen: c.openArtist,
                        inline: true,
                        style: Cristal.ui(13, weight: 500, color: pal.text2),
                      ),
                    ],
                  ),
                ),
                if (wide) ...[
                  SizedBox(width: list ? 12 : 16),
                  Expanded(
                    flex: list ? 10 : 6,
                    child: Text(
                      t.album ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cristal.ui(13, weight: 500, color: pal.text2),
                    ),
                  ),
                  if (list)
                    SizedBox(
                      width: 124,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: _FormatTag(track: t),
                      ),
                    ),
                  if (list) const SizedBox(width: 12),
                  SizedBox(
                    width: list ? 56 : 64,
                    child: Text(
                      list
                          ? _shortDuration(t.duration)
                          : formatTrackDuration(t.duration),
                      textAlign: TextAlign.end,
                      style: Cristal.mono(13, color: pal.text2, tracking: 0),
                    ),
                  ),
                ],
                if (list) ...[
                  const SizedBox(width: 12),
                  _ListMenuButton(
                    controller: c,
                    track: t,
                    extras: extras,
                    liked: active && c.favoriteIds.contains(t.id),
                  ),
                ] else ...[
                  const SizedBox(width: 8),
                  TrackMenuButton(
                    controller: c,
                    track: t,
                    extras: extras,
                    quickAdd: true,
                    quickAddVisible: hot,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `3:48`, without padding the minutes.
String _shortDuration(Duration value) =>
    formatTrackDuration(value).replaceFirst(RegExp('^0'), '');

/// Codec as written in the design; imported files say they are local.
String _formatLabel(Track track) {
  final code = modernFormatLabel(track);
  final label = code == 'OPUS' ? 'Opus' : code;
  return isImportedFile(track) && code != 'LOCAL' ? '$label local' : label;
}

/// Single 40 px menu column of the playlist table; the liked song that is
/// playing shows its heart there.
class _ListMenuButton extends StatelessWidget {
  const _ListMenuButton({
    required this.controller,
    required this.track,
    required this.extras,
    required this.liked,
  });

  final AppController controller;
  final Track track;
  final List<TrackMenuExtra> extras;
  final bool liked;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return SizedBox(
      width: 40,
      height: 48,
      child: PopupMenuButton<VoidCallback>(
        tooltip: 'Opciones de ${track.title}',
        padding: EdgeInsets.zero,
        icon: Icon(
          liked ? Icons.favorite : Icons.more_horiz,
          size: 18,
          color: liked ? pal.like : pal.text2,
        ),
        onSelected: (run) => run(),
        itemBuilder: (_) =>
            TrackActions(context, controller).entries(track, extras: extras),
      ),
    );
  }
}

class _FormatTag extends StatelessWidget {
  const _FormatTag({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final tag = Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: pal.signal),
        ),
        child: Text(
          _formatLabel(track),
          style: Cristal.mono(12, color: pal.signal, tracking: 0),
        ),
      ),
    );
    if (!track.isLocal || isImportedFile(track)) return tag;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: tag),
        const SizedBox(width: 6),
        Icon(
          Icons.check,
          size: 16,
          color: pal.signal,
          semanticLabel: 'Descargada',
        ),
      ],
    );
  }
}
