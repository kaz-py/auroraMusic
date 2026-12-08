import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/atelier_theme.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/atelier_widgets.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';

/// Cover + serif title + artist. Takes whatever width it is given.
class AtelierTile extends StatelessWidget {
  const AtelierTile({
    super.key,
    required this.track,
    required this.title,
    required this.subtitle,
    required this.tooltip,
    required this.onPlay,
    this.reason,
    this.round = false,
  });
  final Track track;
  final String title, subtitle, tooltip;
  final String? reason;
  final bool round;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final t = AtelierTokens.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPlay,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: round
                    ? ClipOval(child: Artwork.fill(track: track))
                    : AtelierCover(track: track),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.serif(19, height: 1.15),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.ui(13, color: t.ink2),
              ),
              if (reason != null) ...[
                const SizedBox(height: 4),
                Text(
                  reason!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.ui(12, color: t.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal row of 168 px cards (height by content).
class AtelierShelf extends StatelessWidget {
  const AtelierShelf({super.key, required this.count, required this.builder});
  final int count;
  final Widget Function(int index) builder;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return SizedBox(
      height: 168 + 96 * scale.clamp(1.0, 2.0),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 20),
        itemBuilder: (context, i) => SizedBox(width: 168, child: builder(i)),
      ),
    );
  }
}

/// Editorial rhythm: one large cover and several small ones aligned to the
/// baseline.
class AtelierEditorial extends StatelessWidget {
  const AtelierEditorial({super.key, required this.data, required this.items});
  final HomePageData data;
  final List<(Track, String?)> items;

  @override
  Widget build(BuildContext context) {
    final c = data.controller;
    final tracks = [for (final (tr, _) in items) tr];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 24),
            SizedBox(
              width: i == 0 ? 220 : 160,
              child: HomeTrackCard(
                controller: c,
                track: item.$1,
                reason: i == 0 ? item.$2 : null,
                actionLabel: 'Reproducir',
                onPlay: () =>
                    data.play(context, item.$1, tracks, replaceQueue: false),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class AtelierPlaylistTile extends StatelessWidget {
  const AtelierPlaylistTile({
    super.key,
    required this.controller,
    required this.playlist,
    required this.onOpen,
  });
  final AppController controller;
  final MusicPlaylist playlist;
  final ValueChanged<MusicPlaylist> onOpen;

  @override
  Widget build(BuildContext context) {
    final ids = playlist.trackIds.toSet();
    final first = controller.tracks
        .where((t) => ids.contains(t.id) && t.artworkUrl?.isNotEmpty == true)
        .firstOrNull;
    final n = playlist.trackIds.length;
    return AtelierTile(
      track:
          first ??
          Track(id: 'pl:${playlist.id}', title: playlist.name, artist: ''),
      title: playlist.name,
      subtitle: '$n ${n == 1 ? 'canción' : 'canciones'}',
      tooltip: 'Abrir lista ${playlist.name}',
      onPlay: () => onOpen(playlist),
    );
  }
}
