import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/home/presentation/themes/slush/slush_home_widgets.dart';

String _mmss(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Lilac «Seguir escuchando» card: current track (or the latest recent one),
/// progress, lime Play, «Ver álbum» and a FLAC chip when the file is FLAC.
class SlushHomeNowCard extends StatelessWidget {
  const SlushHomeNowCard({
    super.key,
    required this.controller,
    required this.pool,
    required this.onSearch,
    required this.innerWidth,
    this.onSearchQuery,
  });
  final AppController controller;
  final List<Track> pool;

  /// Usable card width (without padding): decides the cover size without a
  /// LayoutBuilder, so it can live inside an IntrinsicHeight.
  final double innerWidth;
  final VoidCallback onSearch;
  final ValueChanged<String>? onSearchQuery;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final p = context.slush;
      final cur = c.currentTrack;
      final track = cur ?? c.recentTracks.firstOrNull ?? pool.firstOrNull;
      final isCur = cur != null && track?.id == cur.id;
      final dur = isCur ? c.audio.duration : Duration.zero;
      final pos = isCur ? c.audio.position : Duration.zero;
      final frac = dur > Duration.zero
          ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
          : 0.0;
      final playing = isCur && c.audio.isPlaying;
      final meta = [
        if (track != null) track.artist,
        if (isCur && c.queue.length > 1)
          'pista ${c.queueIndex + 1} de ${c.queue.length}',
        if (dur > pos) 'quedan ${_mmss(dur - pos)}',
      ].join(' · ');
      final flac = track?.localPath?.toLowerCase().endsWith('.flac') ?? false;
      void play() {
        if (track == null) return onSearch();
        if (isCur) {
          c.togglePlayback();
        } else {
          c.playTrack(track, context: pool.isEmpty ? [track] : pool);
        }
      }

      return DecoratedBox(
        decoration: slushHomeCardDecoration(context, Slush.lilacHero),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Builder(
            builder: (context) {
              final narrow = innerWidth < 520;
              final cover = narrow ? 120.0 : 172.0;
              final info = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SlushHomeTag('Seguir escuchando'),
                  const SizedBox(height: 12),
                  Text(
                    track?.title ?? 'Tu música aparece aquí',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: slushHeadline(
                      narrow ? 26 : 34,
                      height: 1.05,
                      color: Slush.ink,
                    ),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      meta,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Slush.ink,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Semantics(
                    label: 'Progreso',
                    value: '${(frac * 100).round()} %',
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: p.paper,
                        shape: StadiumBorder(side: p.border),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: SizedBox(
                          height: 14,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: frac,
                              heightFactor: 1,
                              child: ColoredBox(color: p.violetAccent),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SlushHomeCircle(
                        size: 60,
                        fill: Slush.lime,
                        icon: playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        label: playing ? 'Pausar' : 'Reproducir',
                        onTap: play,
                      ),
                      if (track != null)
                        SlushHomePill(
                          'Ver álbum',
                          () => onSearchQuery != null
                              ? onSearchQuery!(track.album ?? track.title)
                              : onSearch(),
                        ),
                      if (flac)
                        const SlushHomeTag(
                          'FLAC',
                          fill: Slush.ink,
                          fg: Slush.lime,
                          mono: true,
                        ),
                    ],
                  ),
                ],
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SlushCover(track: track, side: cover, shadow: true),
                  SizedBox(width: cover > 130 ? 28 : 16),
                  Expanded(child: info),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}
