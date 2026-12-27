/// Square playlist cover for the Modern home: a 2x2 mosaic, a single artwork,
/// or a gradient with the initial when the playlist has no tracks.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Minimum tracks needed to draw the 2x2 mosaic.
const int kModernCoverMosaicTracks = 4;

class ModernPlaylistCover extends StatelessWidget {
  const ModernPlaylistCover({
    super.key,
    required this.playlist,
    required this.tracks,
    required this.size,
  });

  final MusicPlaylist playlist;
  final List<Track> tracks;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (tracks.length >= kModernCoverMosaicTracks) {
      final half = size / 2;
      return SizedBox.square(
        dimension: size,
        child: Column(
          children: [
            for (var r = 0; r < 2; r++)
              Row(
                children: [
                  for (var c = 0; c < 2; c++)
                    Artwork(track: tracks[r * 2 + c], size: half, radius: 0),
                ],
              ),
          ],
        ),
      );
    }
    if (tracks.isNotEmpty) {
      return Artwork(track: tracks.first, size: size, radius: 0);
    }
    final name = playlist.name.trim();
    final hue = (name.hashCode.abs() % 360).toDouble();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            HSLColor.fromAHSL(1, hue, .45, .45).toColor(),
            HSLColor.fromAHSL(1, (hue + 40) % 360, .45, .28).toColor(),
          ],
        ),
      ),
      child: Text(
        name.isEmpty ? '♪' : name.characters.first.toUpperCase(),
        style: TextStyle(
          fontSize: size * .38,
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: .85),
        ),
      ),
    );
  }
}
