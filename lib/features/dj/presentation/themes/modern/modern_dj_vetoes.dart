import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// «Vetos del DJ»: vetoed artists and disliked tracks, each one undoable.
class ModernDjVetoes extends StatelessWidget {
  const ModernDjVetoes({
    super.key,
    required this.controller,
    required this.onHide,
    this.minHeight = 0,
  });

  final AppController controller;
  final VoidCallback onHide;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pal = Cristal.of(context);
    final count = c.vetoedArtists.length + c.dislikedTracks.length;
    final muted = Cristal.ui(11.5, weight: 500, color: pal.text2);
    return ModernPanel(
      radius: 24,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (minHeight - 30).clamp(0.0, double.infinity),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Vetos del DJ',
                        style: Cristal.ui(16, weight: 800, color: pal.text),
                      ),
                    ),
                    ModernPill('$count', color: pal.accent),
                    const SizedBox(width: 6),
                    ModernIconButton(
                      tooltip: 'Ocultar panel',
                      onPressed: onHide,
                      icon: Icons.view_sidebar_outlined,
                      size: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'No se repiten ni en radio ni en la cola. Deshacé cuando '
                  'quieras.',
                  style: muted,
                ),
                Divider(height: 18, color: pal.border),
                for (final artist in c.vetoedArtists)
                  _VetoRow(
                    leading: _Initial(artist),
                    title: artist,
                    kind: 'Artista · no recomendar',
                    onUndo: () => c.undoVetoArtist(artist),
                  ),
                for (final track in c.dislikedTracks)
                  _VetoRow(
                    leading: Artwork(track: track, size: 32, radius: 8),
                    title: track.title,
                    kind: 'Canción · no me gusta',
                    onUndo: () => c.undoDislike(track),
                  ),
                if (count == 0) Text('Todavía no vetaste nada.', style: muted),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Divider(height: 18, color: pal.border),
                Text(
                  'Se guardan en tu cuenta y en la sincronización.',
                  style: muted,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Round artist avatar with the initial.
class _Initial extends StatelessWidget {
  const _Initial(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return CircleAvatar(
      radius: 16,
      backgroundColor: pal.accent.withValues(alpha: .16),
      child: Text(
        name.characters.first.toUpperCase(),
        style: Cristal.ui(14, weight: 800, color: pal.accent),
      ),
    );
  }
}

class _VetoRow extends StatelessWidget {
  const _VetoRow({
    required this.leading,
    required this.title,
    required this.kind,
    required this.onUndo,
  });

  final Widget leading;
  final String title, kind;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 5, 0, 5),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Cristal.ui(12.5, weight: 700, color: pal.text),
                ),
                Text(
                  kind,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Cristal.ui(10.5, weight: 500, color: pal.text2),
                ),
              ],
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onUndo,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Deshacer',
                style: Cristal.ui(10.5, weight: 700, color: pal.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
