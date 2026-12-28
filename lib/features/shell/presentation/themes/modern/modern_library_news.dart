import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/domain/follow_models.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Releases listed at most.
const _maxNews = 12;

/// New releases of the followed artists, with "mark as seen". Takes no room
/// when there is none.
class ModernLibraryNews extends StatelessWidget {
  const ModernLibraryNews({super.key, required this.data});

  final LibraryPageData data;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: data.followService,
    builder: (context, _) {
      final news = data.followService.news.take(_maxNews).toList();
      if (news.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const ModernSectionTitle('Novedades de tus artistas'),
                ModernChip(
                  label: 'Marcar como vistas',
                  icon: Icons.done_all,
                  onTap: data.followService.dismissNews,
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final release in news)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _ReleaseRow(
                  key: ValueKey('news-${release.id}'),
                  release: release,
                  onOpen: () => data.onOpenEntry(release.entry),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _ReleaseRow extends StatelessWidget {
  const _ReleaseRow({super.key, required this.release, required this.onOpen});

  final NewRelease release;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: pal.border),
        ),
        child: Row(
          children: [
            Artwork(
              track: Track(
                id: 'release:${release.id}',
                title: release.title,
                artist: release.artistName,
                artworkUrl: release.artworkUrl,
              ),
              artworkContext: ArtworkContext.thumbnail,
              size: 44,
              radius: 8,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    release.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(15, weight: 700, color: pal.text),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    release.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(13, weight: 500, color: pal.text2),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Abrir ${release.title}',
              color: pal.text2,
              icon: const Icon(Icons.play_arrow_rounded),
              onPressed: onOpen,
            ),
          ],
        ),
      ),
    );
  }
}
