/// Artist tiles shared by the artist list and detail views.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

class ArtistEntry {
  ArtistEntry(this.tracks, {String? name, this.imageUrl}) : _name = name;

  final List<Track> tracks;
  final String? _name;
  final String? imageUrl;
  String get name => _name ?? tracks.first.artist.trim();

  /// Photo of the followed artist or, if there is none, the cover of one of
  /// their songs.
  Track get cover {
    if (imageUrl?.isNotEmpty == true) {
      return Track(
        id: 'follow:$key',
        title: name,
        artist: name,
        artworkUrl: imageUrl,
      );
    }
    return tracks.where((t) => t.artworkUrl?.isNotEmpty == true).firstOrNull ??
        tracks.firstOrNull ??
        Track(id: 'follow:$key', title: name, artist: name);
  }

  String get countLabel => tracks.isEmpty
      ? 'Siguiendo'
      : '${tracks.length} ${tracks.length == 1 ? 'canción' : 'canciones'}';
  String get key => name.toLowerCase();
}

/// The artists the page lists, by name: the followed ones (with or without
/// library tracks) or, without a follow service, those of [tracks].
List<ArtistEntry> artistEntries(List<Track> tracks, FollowService? follow) {
  final groups = <String, List<Track>>{};
  for (final track in tracks) {
    final name = track.artist.trim();
    if (name.isEmpty) continue;
    (groups[name.toLowerCase()] ??= []).add(track);
  }
  final artists = follow != null
      ? [
          for (final a in follow.artists)
            ArtistEntry(
              groups[a.name.toLowerCase().trim()] ?? const [],
              name: a.name.trim(),
              imageUrl: a.imageUrl,
            ),
        ]
      : groups.values.map(ArtistEntry.new).toList();
  return artists
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

class BrasaArtistTrackRow extends StatelessWidget {
  const BrasaArtistTrackRow({
    super.key,
    required this.index,
    required this.track,
    required this.onPlay,
    this.controller,
  });
  final int index;
  final Track track;
  final VoidCallback onPlay;
  final AppController? controller;

  @override
  Widget build(BuildContext context) {
    final playing = controller?.currentTrack?.id == track.id;
    final d = track.duration;
    final time =
        '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    Widget row(BuildContext context, bool hot) => Tooltip(
      message: 'Reproducir ${track.title}',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: Brasa.graphite,
          onTap: onPlay,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '$index',
                    style: TextStyle(
                      fontSize: 14,
                      color: playing ? Brasa.accent : Brasa.steel,
                    ),
                  ),
                ),
                Artwork(track: track, size: 40, radius: 4),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: playing ? Brasa.accent : Brasa.cream,
                    ),
                  ),
                ),
                Text(
                  time,
                  style: const TextStyle(fontSize: 14, color: Brasa.steel),
                ),
                if (controller != null)
                  TrackMenuButton(
                    controller: controller!,
                    track: track,
                    quickAdd: true,
                    quickAddVisible: hot,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return RepaintBoundary(
      child: controller == null
          ? row(context, true)
          : TrackActionsRegion(
              controller: controller!,
              track: track,
              builder: row,
            ),
    );
  }
}

/// Slush: circular avatar with a `line` border, 1-2 centered name lines and a
/// count. Hover/press = color layer only (no scale or shadow).
class SlushArtistTile extends StatelessWidget {
  const SlushArtistTile({super.key, required this.artist, required this.onTap});

  final ArtistEntry artist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    return Tooltip(
      message: 'Abrir ${artist.name}',
      child: SlushPressable(
        onTap: onTap,
        radius: SlushRadius.r24,
        elevation: SlushElevation.none,
        pressedScale: 1,
        minSize: 0,
        semanticLabel: 'Abrir ${artist.name}',
        child: Padding(
          padding: const EdgeInsets.all(SlushSpacing.s8),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final d = box.maxWidth;
                  return DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.fromBorderSide(p.border),
                    ),
                    child: Artwork(
                      track: artist.cover,
                      artworkContext: ArtworkContext.card,
                      size: d,
                      radius: d / 2,
                    ),
                  );
                },
              ),
              const SizedBox(height: SlushSpacing.s8),
              Text(
                artist.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              Text(
                artist.countLabel,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: p.ink2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ArtistTile extends StatelessWidget {
  const ArtistTile({super.key, required this.artist, required this.onTap});

  final ArtistEntry artist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cover = artist.cover;
    if (isModern(context)) {
      return ModernCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Artwork(
              track: cover,
              artworkContext: ArtworkContext.thumbnailDetail,
              radius: 32,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    artist.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    artist.countLabel,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      );
    }
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: StudioPalette.of(context),
      child: InkWell(
        onTap: onTap,
        borderRadius: StudioPalette.of(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Artwork(
                track: cover,
                artworkContext: ArtworkContext.thumbnailDetail,
                radius: 32,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      artist.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      artist.countLabel,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class ArtistTrackTile extends StatelessWidget {
  const ArtistTrackTile({
    super.key,
    required this.track,
    required this.onPlay,
    this.controller,
  });

  final AppController? controller;
  final Track track;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final modern = isModern(context);
    final playIcon = modern
        ? Icon(Icons.play_arrow_rounded, color: Tracky.navy)
        : const Icon(Icons.play_arrow_rounded);
    final playStyle = modern
        ? IconButton.styleFrom(
            backgroundColor: Tracky.mint,
            hoverColor: Tracky.mint.withValues(alpha: .7),
          )
        : null;
    Widget tile(BuildContext context, bool hot) => ListTile(
      shape: modern
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))
          : null,
      hoverColor: modern
          ? Theme.of(context).colorScheme.surfaceContainerLow
          : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Artwork(
        track: track,
        artworkContext: ArtworkContext.thumbnail,
        radius: 4,
      ),
      title: Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (track.album?.trim().isNotEmpty == true) track.album!.trim(),
          _duration(track.duration),
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: controller == null
          ? IconButton(
              tooltip: 'Reproducir ${track.title}',
              onPressed: onPlay,
              style: playStyle,
              icon: playIcon,
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Reproducir ${track.title}',
                  onPressed: onPlay,
                  style: playStyle,
                  icon: playIcon,
                ),
                TrackMenuButton(
                  controller: controller!,
                  track: track,
                  quickAdd: true,
                  quickAddVisible: hot,
                ),
              ],
            ),
      onTap: onPlay,
    );
    return controller == null
        ? tile(context, true)
        : TrackActionsRegion(
            controller: controller!,
            track: track,
            builder: tile,
          );
  }

  String _duration(Duration duration) =>
      '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';
}
