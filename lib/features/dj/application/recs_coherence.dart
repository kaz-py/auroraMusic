import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/recs_taste.dart';

/// Seed artists from highest to lowest weight: the current track, the profile,
/// recently listened and favorites. The queue is NOT included (avoids drift).
List<String> _seedArtists(
  Map<String, double> features,
  Set<String> favoriteArtists,
  Set<String> listenedArtists,
  Track? current,
) => {
  if (current != null) ...coherenceArtists(current),
  ...recsFeatureTop(features, 'a:', 12),
  ...listenedArtists,
  ...favoriteArtists,
}.toList();

/// Artists to warm in the graph before ranking (current + first 8).
List<String> seedGraphArtists({
  required Map<String, double> features,
  Set<String> favoriteArtists = const {},
  Set<String> listenedArtists = const {},
  Track? current,
}) => {
  if (current != null) djPrimaryArtist(current),
  ..._seedArtists(features, favoriteArtists, listenedArtists, current).take(8),
}.where((a) => a.isNotEmpty).toList();

/// First-hop neighbors plus the artists appearing in the lists of at least two
/// of them (second hop). Cached-only: no network.
Set<String> _withSecondHop(ArtistGraph graph, Set<String> first) {
  final counts = <String, int>{};
  for (final n in first) {
    for (final m in graph.neighborsOf(n)) {
      counts.update(m, (c) => c + 1, ifAbsent: () => 1);
    }
  }
  return {
    ...first,
    for (final e in counts.entries)
      if (e.value >= 2) e.key,
  };
}

/// Coherence context shared by queue, engine and DJ: profile artists, the
/// current track, favorites and recent listens; neighbors and tags from [graph].
CoherenceContext seedCoherence({
  required Map<String, double> features,
  Set<String> favoriteArtists = const {},
  Set<String> listenedArtists = const {},
  Track? current,
  ArtistGraph? graph,
}) {
  final artists = _seedArtists(
    features,
    favoriteArtists,
    listenedArtists,
    current,
  );
  final currentArtist = current == null ? null : djPrimaryArtist(current);
  return CoherenceContext(
    artists: artists,
    neighbors: graph == null
        ? const []
        : _withSecondHop(graph, {
            for (final a in seedGraphArtists(
              features: features,
              favoriteArtists: favoriteArtists,
              listenedArtists: listenedArtists,
              current: current,
            ))
              ...graph.neighborsOf(a),
          }),
    genres: {
      ...recsFeatureTop(features, 'g:', 6),
      ...?current?.genres,
      if (graph != null) ...[
        if (currentArtist != null) ...graph.tagsOf(currentArtist),
        for (final a in recsFeatureTop(features, 'a:', 3)) ...graph.tagsOf(a),
      ],
    },
    decade: current == null ? null : djDecade(current),
  );
}

/// Decade of the track when it can be inferred (genre «80s», year in album/title).
int? djDecade(Track t) {
  final text = '${t.genres.join(' ')} ${t.album ?? ''} ${t.title}'
      .toLowerCase();
  final year = RegExp(r'\b(19[5-9]\d|20[0-2]\d)\b').firstMatch(text);
  if (year != null) return int.parse(year.group(1)!) ~/ 10 * 10;
  final short = RegExp(r'\b(?:19|20)?([5-9]0|[0-2]0)s\b').firstMatch(text);
  if (short == null) return null;
  final d = int.parse(short.group(1)!);
  return d >= 50 ? 1900 + d : 2000 + d;
}

/// First real genre of the track (ignores decade-like tags).
String? recsGenre(Track t) {
  for (final g in t.genres) {
    final v = g.trim().toLowerCase();
    if (v.isNotEmpty && !RegExp(r'^(19|20)?\d0s$').hasMatch(v)) return v;
  }
  return null;
}
