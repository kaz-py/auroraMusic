/// What the artist page shows about one artist, built only from the library,
/// the favourites and the listening events kept on this device.
library;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';

final _creditSeparator = RegExp(r'\s*(?:,|&| x | feat\.?| ft\.?)\s*');

String _norm(String value) => value.trim().toLowerCase();

/// Tracks credited to [name] alone or with [name] as the first credit.
List<Track> artistTracks(String name, Iterable<Track> tracks) {
  final key = _norm(name);
  if (key.isEmpty) return const [];
  return [
    for (final track in tracks)
      if (_norm(track.artist) == key ||
          _norm(track.artist.split(_creditSeparator).first) == key)
        track,
  ];
}

/// The other artists credited on [track], or null when [name] is the only one.
String? collaborators(String name, Track track) {
  if (_norm(track.artist) == _norm(name)) return null;
  final others = [
    for (final part in track.artist.split(_creditSeparator))
      if (part.trim().isNotEmpty && _norm(part) != _norm(name)) part.trim(),
  ];
  return others.isEmpty ? null : others.join(', ');
}

/// Completed plays per track id.
Map<String, int> completedPlays(Iterable<DjEvent> events) {
  final plays = <String, int>{};
  for (final event in events) {
    if (event.signal != DjSignal.complete) continue;
    plays.update(event.trackId, (n) => n + 1, ifAbsent: () => 1);
  }
  return plays;
}

/// [tracks] ordered by how much the user listens to them: completed plays,
/// then liked songs, then the most recently played.
List<Track> byListening(
  List<Track> tracks, {
  Map<String, int> plays = const {},
  Set<String> favoriteIds = const {},
  List<Track> recent = const [],
}) {
  final recency = {for (final (i, track) in recent.indexed) track.id: i};
  final position = {for (final (i, track) in tracks.indexed) track.id: i};
  int compare(Track a, Track b) {
    var order = (plays[b.id] ?? 0).compareTo(plays[a.id] ?? 0);
    if (order != 0) return order;
    order = (favoriteIds.contains(b.id) ? 1 : 0).compareTo(
      favoriteIds.contains(a.id) ? 1 : 0,
    );
    if (order != 0) return order;
    order = (recency[a.id] ?? recent.length).compareTo(
      recency[b.id] ?? recent.length,
    );
    return order != 0 ? order : position[a.id]!.compareTo(position[b.id]!);
  }

  return [...tracks]..sort(compare);
}

/// The albums named by [tracks], each with its tracks, largest first.
List<({String title, List<Track> tracks})> artistAlbums(List<Track> tracks) {
  final grouped = <String, List<Track>>{};
  for (final track in tracks) {
    final title = track.album?.trim() ?? '';
    if (title.isEmpty) continue;
    (grouped[title.toLowerCase()] ??= []).add(track);
  }
  return [
    for (final group in grouped.values)
      (title: group.first.album!.trim(), tracks: group),
  ]..sort((a, b) {
    final order = b.tracks.length.compareTo(a.tracks.length);
    return order != 0
        ? order
        : a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
}
