import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_cover.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_view_mode.dart';

class SlushSidebarPlaylistRow extends StatelessWidget {
  const SlushSidebarPlaylistRow({
    super.key,
    required this.controller,
    required this.playlist,
    required this.onTap,
  });
  final AppController controller;
  final MusicPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SlushRadius.r12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: [
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.fromBorderSide(p.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: PlaylistCover(
                  playlist: playlist,
                  tracks: playlistCoverTracks(controller, playlist),
                  size: 32,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
            ),
            Text(
              '${playlist.trackIds.length}',
              style: TextStyle(
                fontSize: 12,
                color: p.ink2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

/// Lilac engine-status pill (mint dot = ready).
class SlushSidebarEngineStatus extends StatelessWidget {
  const SlushSidebarEngineStatus({super.key, required this.buffering});
  final bool buffering;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: dark ? p.raised : Slush.lilac,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SlushRadius.r12),
          side: p.border,
        ),
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'DAC · NO MEDIDA',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: slushMono(9.5, color: p.ink, letterSpacing: .4),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: buffering ? Slush.yellow : Slush.mint,
                    shape: BoxShape.circle,
                    border: Border.fromBorderSide(
                      BorderSide(color: p.line, width: 1.5),
                    ),
                  ),
                  child: const SizedBox.square(dimension: 8),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    buffering
                        ? 'Preparando buffer'
                        : 'Motor de reproducción listo',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, height: 1.15, color: p.ink2),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dashed pill outline (music folder).
class SlushSidebarDashedPill extends CustomPainter {
  const SlushSidebarDashedPill(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1),
      const Radius.circular(SlushRadius.r12),
    );
    final path = Path()..addRRect(r);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(SlushSidebarDashedPill old) => old.color != color;
}
