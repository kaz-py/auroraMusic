import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Number of playlist tracks previewed before «y N más».
const _previewTracks = 5;

/// Square outlined button used for the row actions of the add sheet.
class ModernJamRowButton extends StatelessWidget {
  const ModernJamRowButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ModernOutlineButton(
    label: tooltip,
    icon: icon,
    iconOnly: true,
    height: 40,
    radius: 20,
    onPressed: onPressed,
  );
}

/// A track with its add button.
class ModernJamTrackRow extends StatelessWidget {
  const ModernJamTrackRow({
    super.key,
    required this.track,
    required this.subtitle,
    required this.tooltip,
    required this.onAdd,
    this.lead,
  });
  final Track track;
  final String subtitle, tooltip;
  final VoidCallback? onAdd;

  /// Optional widget before the subtitle (the avatar of who it is for).
  final Widget? lead;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Artwork(
            track: track,
            artworkContext: ArtworkContext.thumbnail,
            size: 36,
            radius: 8,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Cristal.ui(14, weight: 700, color: pal.text),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (lead != null) ...[lead!, const SizedBox(width: 6)],
                    Expanded(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(13, weight: 500, color: pal.text2),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ModernJamRowButton(
            icon: Icons.add,
            tooltip: tooltip,
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// Centered message with an optional action for empty tabs.
class ModernJamEmpty extends StatelessWidget {
  const ModernJamEmpty({
    super.key,
    required this.text,
    required this.icon,
    this.action,
  });
  final String text;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: pal.accent),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Cristal.ui(14, weight: 500, color: pal.text2),
            ),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

/// A playlist that expands to its preview and the three add modes.
class ModernJamPlaylistRow extends StatefulWidget {
  const ModernJamPlaylistRow({
    super.key,
    required this.playlist,
    required this.tracks,
    required this.canAdd,
    required this.running,
    required this.isHost,
    required this.onAdd,
  });
  final MusicPlaylist playlist;
  final List<Track> tracks;
  final bool canAdd, running, isHost;
  final void Function(JamAddMode mode, String label) onAdd;

  @override
  State<ModernJamPlaylistRow> createState() => _ModernJamPlaylistRowState();
}

class _ModernJamPlaylistRowState extends State<ModernJamPlaylistRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final tracks = widget.tracks;
    final ready = widget.canAdd && !widget.running;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(Icons.queue_music, size: 22, color: pal.text2),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.playlist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(14, weight: 700, color: pal.text),
                      ),
                      Text(
                        '${tracks.length} canciones',
                        style: Cristal.ui(13, weight: 500, color: pal.text2),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _open ? Icons.expand_less : Icons.expand_more,
                  color: pal.text2,
                ),
              ],
            ),
          ),
        ),
        if (_open) ...[
          if (tracks.isEmpty)
            Text(
              'Esta playlist no tiene canciones disponibles.',
              style: Cristal.ui(13, weight: 500, color: pal.text2),
            )
          else ...[
            for (final t in tracks.take(_previewTracks))
              Text(
                '• ${t.title} — ${t.artist}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(12, weight: 500, color: pal.text2),
              ),
            if (tracks.length > _previewTracks)
              Text(
                'y ${tracks.length - _previewTracks} más',
                style: Cristal.ui(12, weight: 500, color: pal.text2),
              ),
            const SizedBox(height: 6),
            Text(
              tracks.length > _previewTracks
                  ? 'Se añadirán por lotes y se respetan los topes de la Jam.'
                  : 'Se respetan los topes de la Jam.',
              style: Cristal.ui(11.5, weight: 500, color: pal.text3),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ModernOutlineButton(
                  label: 'Añadir al final',
                  icon: Icons.playlist_add,
                  primary: true,
                  height: 40,
                  fontSize: 14,
                  onPressed: ready
                      ? () => widget.onAdd(JamAddMode.end, 'Añadiendo al final')
                      : null,
                ),
                if (widget.isHost)
                  ModernOutlineButton(
                    label: 'Reproducir ahora',
                    icon: Icons.play_arrow,
                    height: 40,
                    fontSize: 14,
                    onPressed: widget.running
                        ? null
                        : () =>
                              widget.onAdd(JamAddMode.playNow, 'Reproduciendo'),
                  ),
                ModernOutlineButton(
                  label: 'Mezclar',
                  icon: Icons.shuffle,
                  height: 40,
                  fontSize: 14,
                  onPressed: ready
                      ? () => widget.onAdd(JamAddMode.shuffle, 'Mezclando')
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}
