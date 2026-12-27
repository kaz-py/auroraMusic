import 'package:flutter/material.dart';

import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_track_row.dart';
import 'package:aurora_music/shared/widgets/follow_widgets.dart';
import 'package:aurora_music/shared/widgets/shell_empty_state.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Detail of an album or artist opened from the results: header with the
/// actions and the track rows (sliver).
class ModernSearchDetail extends StatelessWidget {
  const ModernSearchDetail({
    super.key,
    required this.data,
    required this.entry,
  });

  final SearchPageData data;
  final SearchEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = data.controller;
    final pal = Cristal.of(context);
    final tracks = c.searchDetailTracks;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Volver a los resultados',
              icon: Icon(Icons.arrow_back, color: pal.text2),
              onPressed: () => c.openSearchEntry(null),
            ),
            Expanded(
              child: Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(
                  32,
                  weight: 800,
                  color: pal.text,
                  tracking: -.025,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (entry.kind == SearchKind.artists)
              FollowButton(
                service: data.followService,
                name: entry.title,
                browseId: entry.browseId,
                imageUrl: entry.artworkUrl,
              ),
            if (tracks.isNotEmpty) ...[
              ModernOutlineButton(
                label: 'Reproducir todo',
                icon: Icons.play_arrow,
                primary: true,
                onPressed: () => c.playTrack(tracks.first, context: tracks),
              ),
              TrackBatchButtons(controller: c, tracks: tracks),
            ],
          ],
        ),
        if (c.searchDetailLoading)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        const SizedBox(height: 16),
      ],
    );
    if (tracks.isEmpty) {
      return SliverList.list(
        children: [
          header,
          SizedBox(
            height: 320,
            child: c.searchDetailLoading
                ? ShellEmptyState(
                    icon: Icons.album_outlined,
                    title: 'Cargando…',
                    message: entry.title,
                  )
                : ShellEmptyState(
                    icon: c.searchDetailError != null
                        ? Icons.error_outline
                        : Icons.music_off_outlined,
                    title: c.searchDetailError != null
                        ? 'No se pudo cargar'
                        : 'Sin canciones',
                    message:
                        c.searchDetailError ??
                        'Este resultado no tiene canciones.',
                  ),
          ),
        ],
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: header),
        SliverList.builder(
          itemCount: tracks.length,
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ModernTrackRow(
              controller: c,
              track: tracks[i],
              items: tracks,
              onSelectMatch: data.onSelectMatch,
            ),
          ),
        ),
      ],
    );
  }
}
