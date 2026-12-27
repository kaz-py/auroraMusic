import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_track_row.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/shell_track_tile.dart';

/// Result list of the current kind: song rows, album / artist cards or video
/// thumbnails.
class ModernSearchResults extends StatelessWidget {
  const ModernSearchResults({super.key, required this.data});

  final SearchPageData data;

  @override
  Widget build(BuildContext context) {
    final c = data.controller;
    switch (c.searchKind) {
      case SearchKind.songs:
        return SliverList.builder(
          itemCount: c.searchResults.length,
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ModernTrackRow(
              controller: c,
              track: c.searchResults[i],
              items: c.searchResults,
              searchResult: true,
              onSelectMatch: data.onSelectMatch,
            ),
          ),
        );
      case SearchKind.videos:
        return SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 320,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 200,
          ),
          itemCount: c.searchResults.length,
          itemBuilder: (_, i) => _VideoCard(
            track: c.searchResults[i],
            onTap: () => c.playTrack(
              c.searchResults[i],
              context: c.searchResults,
              replaceQueue: false,
            ),
          ),
        );
      case SearchKind.albums:
      case SearchKind.artists:
        return SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 200,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 250,
          ),
          itemCount: c.searchEntries.length,
          itemBuilder: (_, i) => _EntryCard(
            entry: c.searchEntries[i],
            onTap: () => c.openSearchEntry(c.searchEntries[i]),
          ),
        );
    }
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.onTap});

  final SearchEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final artist = entry.kind == SearchKind.artists;
    final track = Track(
      id: 'entry:${entry.browseId}',
      title: entry.title,
      artist: entry.subtitle,
      artworkUrl: entry.artworkUrl,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: artist
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(artist ? 999 : 12),
              child: Artwork.fill(
                track: track,
                artworkContext: ArtworkContext.thumbnail,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(14, weight: 700, color: pal.text, height: 1.2),
          ),
          const SizedBox(height: 4),
          Text(
            artist && entry.subtitle.isEmpty ? 'Artista' : entry.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(13, weight: 500, color: pal.text2),
          ),
        ],
      ),
    );
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.track, required this.onTap});

  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Artwork.fill(
                    track: track,
                    artworkContext: ArtworkContext.thumbnail,
                  ),
                ),
                if (track.duration > Duration.zero)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pal.canvas.withValues(alpha: .72),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        formatTrackDuration(track.duration),
                        style: Cristal.mono(12, color: pal.text, tracking: 0),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(14, weight: 700, color: pal.text, height: 1.2),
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
    );
  }
}
