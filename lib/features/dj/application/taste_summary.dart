import 'package:aurora_music/core/models.dart';

/// What weighs most in the listener's taste, for display.
class TasteSummary {
  const TasteSummary({this.genres = const [], this.artists = const []});

  /// Genres, strongest first.
  final List<String> genres;

  /// Artists, strongest first, each with one of their tracks for its picture.
  final List<({String name, Track track})> artists;

  bool get isEmpty => genres.isEmpty && artists.isEmpty;
}

const _favoriteWeight = 4.0;
const _seedWeight = 3.0;
const _historyWeight = 2.5;
const _playlistWeight = 1.5;

/// Weighs favorites, seed artists, recent plays (newest first) and playlists
/// the same way the DJ seeds its discovery. No signals gives an empty summary.
TasteSummary summarizeTaste({
  required List<Track> library,
  required Set<String> favoriteIds,
  required List<MusicPlaylist> playlists,
  required List<Track> history,
  List<String> seedArtists = const [],
  int maxGenres = 4,
  int maxArtists = 4,
}) {
  final byId = {for (final track in library) track.id: track};
  final genres = <String, double>{};
  final artists = <String, double>{};
  final genreNames = <String, String>{};
  final artistTracks = <String, Track>{};
  String key(String value) => value.trim().toLowerCase();

  void add(Track track, double weight) {
    final artist = key(track.artist);
    if (artist.isNotEmpty) {
      artistTracks.putIfAbsent(artist, () => track);
      artists.update(artist, (v) => v + weight, ifAbsent: () => weight);
    }
    for (final genre in track.genres) {
      final name = key(genre);
      if (name.isEmpty) continue;
      genreNames.putIfAbsent(name, () => genre.trim());
      genres.update(name, (v) => v + weight, ifAbsent: () => weight);
    }
  }

  for (final id in favoriteIds) {
    final track = byId[id];
    if (track != null) add(track, _favoriteWeight);
  }
  for (final id in playlists.expand((p) => p.trackIds).toSet()) {
    final track = byId[id];
    if (track != null) add(track, _playlistWeight);
  }
  for (var i = 0; i < history.length; i++) {
    add(byId[history[i].id] ?? history[i], _historyWeight / (1 + i / 4));
  }
  for (final seed in seedArtists.map(key).toSet()) {
    final track = library.where((t) => key(t.artist) == seed).firstOrNull;
    if (track == null) continue;
    artistTracks.putIfAbsent(seed, () => track);
    artists.update(seed, (v) => v + _seedWeight, ifAbsent: () => _seedWeight);
  }

  List<String> strongest(Map<String, double> scores, int limit) {
    final keys = scores.keys.toList()
      ..sort((a, b) {
        final byScore = scores[b]!.compareTo(scores[a]!);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    return keys.take(limit).toList();
  }

  return TasteSummary(
    genres: [for (final k in strongest(genres, maxGenres)) genreNames[k]!],
    artists: [
      for (final k in strongest(artists, maxArtists))
        (name: artistTracks[k]!.artist.trim(), track: artistTracks[k]!),
    ],
  );
}

/// Where a DJ candidate comes from.
enum CandidateSource {
  youtube('YouTube'),
  playlist('Tu lista'),
  library('Tu biblioteca');

  const CandidateSource(this.label);
  final String label;
}

/// Source of a candidate; [discovered] marks provider results.
CandidateSource candidateSource(
  Track track,
  List<MusicPlaylist> playlists, {
  bool discovered = false,
}) {
  if (discovered) return CandidateSource.youtube;
  return playlists.any((p) => p.trackIds.contains(track.id))
      ? CandidateSource.playlist
      : CandidateSource.library;
}
