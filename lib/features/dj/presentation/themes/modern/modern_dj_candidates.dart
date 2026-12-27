import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/taste_summary.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Row width from which the source badge gets its own column.
const _sourceColumnFrom = 460.0;

/// «Lo que viene, y por qué»: every candidate with its reason and source.
class ModernDjCandidates extends StatelessWidget {
  const ModernDjCandidates({
    super.key,
    required this.controller,
    required this.onSearch,
  });

  final AppController controller;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pal = Cristal.of(context);
    final rows = <({Track track, String reason, CandidateSource source})>[
      for (final r in c.djPanelRecommendations)
        (
          track: r.track,
          reason: r.reason,
          source: candidateSource(r.track, c.playlists),
        ),
      for (final t in c.discoveredRecommendations)
        if (!c.personalDjActive &&
            c.isNativePlayable(t) &&
            c.djFilters.permits(t))
          (
            track: t,
            reason: 'Novedad de YouTube',
            source: candidateSource(t, c.playlists, discovered: true),
          ),
    ];
    final muted = Cristal.ui(11.5, weight: 500, color: pal.text2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  'Lo que viene, y por qué',
                  style: Cristal.ui(19, weight: 800, color: pal.text),
                ),
                Text(
                  c.personalDjActive ? 'En tu cola' : 'Ordenado por tu gusto',
                  style: muted,
                ),
              ],
            ),
          ),
        ),
        if (c.discoveringRecommendations)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.personalDjActive
                      ? 'No hay canciones en cola'
                      : 'No quedan canciones para esta selección',
                  style: Cristal.ui(16, weight: 800, color: pal.text),
                ),
                const SizedBox(height: 6),
                Text(
                  'Prueba otros filtros, actualiza o añade canciones a tu '
                  'biblioteca.',
                  style: Cristal.ui(13, weight: 500, color: pal.text2),
                ),
                const SizedBox(height: 12),
                ModernOutlineButton(
                  label: 'Buscar música',
                  icon: Icons.search,
                  onPressed: onSearch,
                ),
              ],
            ),
          )
        else
          for (final row in rows)
            TrackActionsRegion(
              controller: c,
              track: row.track,
              builder: (context, _) => _CandidateRow(
                controller: c,
                track: row.track,
                reason: row.reason,
                source: row.source,
              ),
            ),
        if (c.recommendationDiscoveryError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
            child: Text(
              'No se pudo buscar: ${c.recommendationDiscoveryError}',
              style: Cristal.ui(12, weight: 500, color: pal.like),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            'Si YouTube no responde, el DJ sigue con tu biblioteca.',
            style: muted,
          ),
        ),
      ],
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({
    required this.controller,
    required this.track,
    required this.reason,
    required this.source,
  });

  final AppController controller;
  final Track track;
  final String reason;
  final CandidateSource source;

  void _play() {
    if (!controller.personalDjActive) {
      controller.playTrack(track, replaceQueue: false);
      return;
    }
    controller.playQueueAt(controller.queue.indexOf(track));
  }

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: _play,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= _sourceColumnFrom;
            return Row(
              children: [
                Artwork(track: track, size: 48, radius: 8),
                const SizedBox(width: 16),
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
                      Text(
                        columns
                            ? '${track.artist} · $reason'
                            : '${track.artist} · $reason · ${source.label}',
                        maxLines: columns ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(12, weight: 500, color: pal.text2),
                      ),
                    ],
                  ),
                ),
                if (columns) ...[
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 150,
                    child: ModernPill(
                      source.label,
                      expand: true,
                      icon: switch (source) {
                        CandidateSource.youtube => Icons.sensors,
                        CandidateSource.playlist => Icons.playlist_play,
                        CandidateSource.library => Icons.library_music_outlined,
                      },
                    ),
                  ),
                ],
                const SizedBox(width: 16),
                ModernIconButton(
                  tooltip: 'Reproducir ${track.title}',
                  onPressed: _play,
                  icon: Icons.play_arrow_rounded,
                ),
                if (!controller.personalDjActive) ...[
                  const SizedBox(width: 2),
                  ModernIconButton(
                    tooltip: 'Añadir ${track.title} a la cola',
                    onPressed: () => controller.addToQueue(track),
                    icon: Icons.add,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
