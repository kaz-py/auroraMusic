/// Desktop sections of the Modern home that follow the «Inicio» board:
/// greeting, playlist row and the followed-artists / recent-downloads pair.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';
import 'package:aurora_music/features/home/presentation/themes/modern/modern_home_widgets.dart';
import 'package:aurora_music/features/home/presentation/themes/modern/modern_playlist_cover.dart';
import 'package:aurora_music/features/library/domain/follow_models.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/home_introduction.dart'
    show studioClock;

/// Playlist tiles per row (the first one is «Me gusta»).
const int kModernHomeTiles = 7;

/// Rows of each of the two bottom lists.
const int kModernHomeListRows = 2;

/// Greeting heading (34 px) plus the sleep timer chip when it is active.
class ModernHomeGreeting extends StatelessWidget {
  const ModernHomeGreeting({super.key, required this.data});

  final HomePageData data;

  @override
  Widget build(BuildContext context) {
    final cr = Cristal.of(context);
    final c = data.controller;
    final sleep = c.sleepRemaining;
    final minutes = sleep == null ? 0 : (sleep.inSeconds / 60).ceil();
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              modernGreeting(studioClock(), c.profileName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cristal.ui(
                34,
                weight: 800,
                color: cr.text,
                tracking: -.025,
                height: 1.1,
              ),
            ),
          ),
        ),
        if (sleep != null)
          Semantics(
            label: 'Temporizador de sueño',
            child: ModernGlass(
              radius: 999,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bedtime_outlined, size: 16, color: cr.text2),
                  const SizedBox(width: 8),
                  Text(
                    minutes < 1 ? 'Dormir · <1 min' : 'Dormir · $minutes min',
                    style: Cristal.ui(13, weight: 600, color: cr.text),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// «Tus listas»: «Me gusta» plus the user's playlists as square covers.
class ModernHomePlaylists extends StatelessWidget {
  const ModernHomePlaylists({super.key, required this.data});

  final HomePageData data;

  @override
  Widget build(BuildContext context) {
    final cr = Cristal.of(context);
    final c = data.controller;
    final byId = {for (final t in c.tracks) t.id: t};
    final lists = c.playlists.take(kModernHomeTiles - 1).toList();
    final liked = c.favoriteIds.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ModernHomeSection(title: 'Tus listas'),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) {
            const gap = 20.0;
            final side =
                (box.maxWidth - gap * (kModernHomeTiles - 1)) /
                kModernHomeTiles;
            return Wrap(
              spacing: gap,
              runSpacing: 24,
              children: [
                ModernHomeSquareTile(
                  side: side,
                  title: 'Me gusta',
                  meta: _count(liked),
                  onTap: data.onLikes,
                  cover: Container(
                    color: cr.like,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.favorite,
                      size: side * .3,
                      color: cr.canvas.withValues(alpha: .45),
                    ),
                  ),
                ),
                for (final p in lists)
                  ModernHomeSquareTile(
                    side: side,
                    title: p.name,
                    meta: _count(p.trackIds.length),
                    onTap: () => data.onOpenPlaylist(p),
                    cover: ModernPlaylistCover(
                      playlist: p,
                      tracks: [
                        for (final id in p.trackIds)
                          if (byId[id] != null) byId[id]!,
                      ],
                      size: side,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  static String _count(int n) => '$n ${n == 1 ? 'canción' : 'canciones'}';
}

/// «De artistas que seguís» and «Descargado hace poco», side by side.
class ModernHomeDuo extends StatelessWidget {
  const ModernHomeDuo({
    super.key,
    required this.data,
    required this.downloads,
    required this.onPlayDownload,
  });

  final HomePageData data;
  final List<Track> downloads;
  final ValueChanged<Track> onPlayDownload;

  @override
  Widget build(BuildContext context) {
    final followed = data.followed.take(kModernHomeListRows).toList();
    final recent = downloads.take(kModernHomeListRows).toList();
    if (followed.isEmpty && recent.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        final artists = _List(
          title: 'De artistas que seguís',
          rows: [for (final a in followed) _artistRow(a)],
        );
        final done = _List(
          title: 'Descargado hace poco',
          rows: [for (final t in recent) _downloadRow(t)],
        );
        if (box.maxWidth < 700) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [artists, const SizedBox(height: 28), done],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: artists),
            const SizedBox(width: 36),
            Expanded(child: done),
          ],
        );
      },
    );
  }

  Widget _artistRow(FollowedArtist a) {
    final release = a.lastReleaseTitle?.trim() ?? '';
    return _Row(
      cover: Track(
        id: 'follow:${a.name.toLowerCase()}',
        title: a.name,
        artist: a.name,
        artworkUrl: a.imageUrl,
      ),
      title: a.name,
      meta: release.isEmpty ? 'Artista seguido' : 'Nuevo: $release',
      onTap: () => data.controller.openArtist(a.name),
    );
  }

  Widget _downloadRow(Track t) => _Row(
    cover: t,
    title: t.title,
    meta: t.artist,
    chip: modernFormatLabel(t),
    onTap: () => onPlayDownload(t),
  );
}

class _List extends StatelessWidget {
  const _List({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ModernHomeSection(title: title),
      const SizedBox(height: 14),
      if (rows.isEmpty)
        Text(
          'Nada por ahora',
          style: Cristal.ui(13, weight: 500, color: Cristal.of(context).text2),
        )
      else
        ...rows,
    ],
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.cover,
    required this.title,
    required this.meta,
    required this.onTap,
    this.chip,
  });

  final Track cover;
  final String title, meta;
  final String? chip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cr = Cristal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Artwork(track: cover, size: 52, radius: 8),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(15, weight: 700, color: cr.text),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(13, weight: 500, color: cr.text2),
                  ),
                ],
              ),
            ),
            if (chip != null) ModernSignalChip(label: chip!),
          ],
        ),
      ),
    );
  }
}
