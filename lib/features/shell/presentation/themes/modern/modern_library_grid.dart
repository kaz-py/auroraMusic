import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/widgets/playlist_cover.dart';
import 'package:aurora_music/features/library/domain/library_collections.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_photo_menu.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_view_mode.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_actions.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_labels.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

const _gridGap = 18.0;

/// Translucent ink of the heart on the coral square, the same in both modes.
const _heartInk = Color(0x660B0D12);

/// Number of grid columns for the available [width].
int modernLibraryColumns(double width) => width >= 1000
    ? 6
    : width >= 760
    ? 4
    : width >= 480
    ? 3
    : 2;

/// Liked songs card (two columns wide) followed by the playlist covers and the
/// dashed "create list" tile.
class ModernLibraryGrid extends StatelessWidget {
  const ModernLibraryGrid({
    super.key,
    required this.data,
    required this.playlists,
    required this.albums,
    required this.onOpenAlbum,
    this.showLikes = true,
    this.showCreate = true,
  });

  final LibraryPageData data;
  final List<MusicPlaylist> playlists;
  final List<LibraryAlbum> albums;
  final ValueChanged<LibraryAlbum> onOpenAlbum;
  final bool showLikes;
  final bool showCreate;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final cols = modernLibraryColumns(box.maxWidth);
      final w = (box.maxWidth - _gridGap * (cols - 1)) / cols;
      return Wrap(
        spacing: _gridGap,
        runSpacing: 20,
        children: [
          if (showLikes)
            ModernLikesCard(
              data: data,
              width: w * 2 + _gridGap,
              minHeight: w + 46,
            ),
          for (final p in playlists)
            SizedBox(
              width: w,
              child: PlaylistPhotoMenu(
                controller: data.controller,
                playlist: p,
                child: _PlaylistTile(data: data, playlist: p, size: w),
              ),
            ),
          for (final album in albums)
            SizedBox(
              width: w,
              child: _Tile(
                onTap: () => onOpenAlbum(album),
                cover: Artwork(
                  track: album.tracks.first,
                  artworkContext: ArtworkContext.card,
                  size: w,
                  radius: 0,
                ),
                title: album.title,
                subtitle: modernAlbumSubtitle(album),
              ),
            ),
          if (showCreate)
            SizedBox(
              width: w,
              child: _CreateTile(onTap: data.onCreatePlaylist, size: w),
            ),
        ],
      );
    },
  );
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    required this.data,
    required this.playlist,
    required this.size,
  });

  final LibraryPageData data;
  final MusicPlaylist playlist;
  final double size;

  @override
  Widget build(BuildContext context) => _Tile(
    onTap: () => data.onSelectPlaylist(playlist),
    cover: PlaylistCover(
      playlist: playlist,
      tracks: playlistCoverTracks(data.controller, playlist),
      size: size,
    ),
    title: playlist.name,
    subtitle: modernPlaylistSubtitle(playlist),
  );
}

/// Square cover with a name and one line of detail.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.onTap,
    required this.cover,
    required this.title,
    required this.subtitle,
  });

  final VoidCallback onTap;
  final Widget cover;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(14), child: cover),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(15, weight: 700, color: pal.text, height: 1.2),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(13, weight: 500, color: pal.text2, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _CreateTile extends StatelessWidget {
  const _CreateTile({required this.onTap, required this.size});

  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomPaint(
            painter: _DashedBorder(pal.border),
            child: SizedBox.square(
              dimension: size,
              child: Icon(Icons.add, size: 32, color: pal.text2),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Crear lista',
            style: Cristal.ui(15, weight: 700, color: pal.text, height: 1.2),
          ),
          const SizedBox(height: 6),
          Text(
            'Vacía, para empezar',
            style: Cristal.ui(13, weight: 500, color: pal.text2, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

/// "Me gusta" card: coral heart, counts and play / shuffle actions.
class ModernLikesCard extends StatelessWidget {
  const ModernLikesCard({
    super.key,
    required this.data,
    required this.width,
    this.minHeight = 0,
  });

  final LibraryPageData data;
  final double width;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final c = data.controller;
    final liked = favoriteTracks(c);
    final offline = liked.where((t) => t.isLocal).length;
    final latest = latestFavorite(c.favoriteIds, c.tracks);
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: data.onSelectLikes,
        child: Container(
          constraints: BoxConstraints(minHeight: minHeight),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: pal.border),
            gradient: RadialGradient(
              center: Alignment.topLeft,
              radius: .9,
              colors: [
                pal.like.withValues(alpha: .12),
                pal.like.withValues(alpha: 0),
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            // The actions sit at the bottom of the stretched card.
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: pal.like,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.favorite, size: 44, color: _heartInk),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Me gusta',
                          style: Cristal.ui(
                            30,
                            weight: 800,
                            color: pal.text,
                            tracking: -.02,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${liked.length} canciones, $offline descargadas',
                          style: Cristal.ui(13, weight: 500, color: pal.text2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  children: [
                    ModernOutlineButton(
                      label: 'Reproducir',
                      icon: Icons.play_arrow,
                      primary: true,
                      onPressed: liked.isEmpty ? null : () => playAll(c, liked),
                    ),
                    const SizedBox(width: 10),
                    ModernOutlineButton(
                      label: 'Aleatorio',
                      icon: Icons.shuffle,
                      iconOnly: true,
                      onPressed: liked.isEmpty
                          ? null
                          : () => playShuffled(c, liked),
                    ),
                    if (latest != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Última: ${latest.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: Cristal.ui(13, weight: 500, color: pal.text2),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
