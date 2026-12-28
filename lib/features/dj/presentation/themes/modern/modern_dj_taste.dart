import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/dj/application/taste_summary.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// «Lo que pesa en tu gusto»; hidden while there are no signals.
class ModernDjTaste extends StatelessWidget {
  const ModernDjTaste({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pal = Cristal.of(context);
    final taste = summarizeTaste(
      library: c.tracks,
      favoriteIds: c.favoriteIds,
      playlists: c.playlists,
      history: c.recentTracks,
      seedArtists: c.djSeedArtists,
    );
    if (taste.isEmpty) return const SizedBox.shrink();
    final label = Cristal.ui(12, weight: 500, color: pal.text2);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ModernPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lo que pesa en tu gusto',
              style: Cristal.ui(16, weight: 800, color: pal.text),
            ),
            if (taste.genres.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Géneros', style: label),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final genre in taste.genres)
                    ModernPill(genre, color: null),
                ],
              ),
            ],
            if (taste.artists.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Artistas', style: label),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final artist in taste.artists)
                    SizedBox(
                      width: 58,
                      child: Column(
                        children: [
                          Artwork(track: artist.track, size: 44, radius: 22),
                          const SizedBox(height: 4),
                          Text(
                            artist.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: Cristal.ui(
                              11,
                              color: pal.text,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
