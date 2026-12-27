import 'dart:math';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';

/// Liked songs in library order.
List<Track> favoriteTracks(AppController c) =>
    c.tracks.where((t) => c.favoriteIds.contains(t.id)).toList();

/// Plays [tracks] from the first one.
Future<void> playAll(AppController c, List<Track> tracks) async {
  if (tracks.isEmpty) return;
  await c.playTrack(tracks.first, context: tracks);
}

/// Turns shuffle on and starts from a random track of [tracks].
Future<void> playShuffled(AppController c, List<Track> tracks) async {
  if (tracks.isEmpty) return;
  c.setShuffle(true);
  await c.playTrack(tracks[Random().nextInt(tracks.length)], context: tracks);
}

/// Starts the download of every track that can still be downloaded.
void downloadAll(AppController c, List<Track> tracks) {
  for (final t in tracks) {
    if (c.canDownloadTrack(t)) c.downloadTrack(t);
  }
}

/// `1 h 38 min` / `42 min` summary of the total duration.
String totalDurationLabel(List<Track> tracks) {
  final minutes = tracks
      .fold<Duration>(Duration.zero, (a, t) => a + t.duration)
      .inMinutes;
  final h = minutes ~/ 60;
  return h > 0 ? '$h h ${minutes % 60} min' : '$minutes min';
}
