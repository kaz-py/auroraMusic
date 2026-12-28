import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// «Suena ahora»: the current track and its negative feedback.
class ModernDjNow extends StatelessWidget {
  const ModernDjNow({super.key, required this.controller, this.onOpenPlayer});
  final AppController controller;
  final VoidCallback? onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pal = Cristal.of(context);
    final track = c.currentTrack;
    return ModernPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Suena ahora',
                  style: Cristal.ui(13, weight: 700, color: pal.text2),
                ),
              ),
              if (c.personalDjActive) ModernPill('Del DJ', color: pal.accent),
            ],
          ),
          const SizedBox(height: 8),
          if (track == null)
            Text(
              'Nada suena todavía.',
              style: Cristal.ui(13, weight: 500, color: pal.text2),
            )
          else ...[
            Row(
              children: [
                Artwork(track: track, size: 48, radius: 10),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(15, weight: 700, color: pal.text),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(13, weight: 500, color: pal.text2),
                      ),
                    ],
                  ),
                ),
                if (onOpenPlayer != null)
                  ModernIconButton(
                    tooltip: 'Ver Reproduciendo',
                    icon: Icons.play_arrow_rounded,
                    onPressed: onOpenPlayer,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, box) {
                final dislike = ModernOutlineButton(
                  label: 'No me gusta',
                  icon: Icons.thumb_down_outlined,
                  height: 32,
                  fontSize: 12,
                  padding: 10,
                  foreground: pal.text2,
                  onPressed: () => c.dislikeTrack(track),
                );
                final veto = ModernOutlineButton(
                  label: 'No recomendar este artista',
                  icon: Icons.block,
                  height: 32,
                  fontSize: 12,
                  padding: 10,
                  foreground: pal.text2,
                  onPressed: () => c.vetoArtist(track.artist),
                );
                final side =
                    box.maxWidth >= 320 &&
                    MediaQuery.textScalerOf(context).scale(1) <= 1.2;
                return side
                    ? Row(
                        children: [
                          dislike,
                          const SizedBox(width: 6),
                          Expanded(child: veto),
                        ],
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [dislike, veto],
                      );
              },
            ),
          ],
        ],
      ),
    );
  }
}
