import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_ranker_v2.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/reco_keys.dart';

export 'package:aurora_music/features/dj/application/reco_keys.dart';

/// Empty inclusions accept every value. Exclusions take precedence.
class DjFilters {
  const DjFilters({
    this.artists = const [],
    this.trackIds = const [],
    this.genres = const [],
    this.excludedArtists = const [],
    this.excludedTrackIds = const [],
    this.excludedGenres = const [],
  });
  final List<String> artists, trackIds, genres;
  final List<String> excludedArtists, excludedTrackIds, excludedGenres;
  static String normalize(String value) => value.trim().toLowerCase();
  bool permits(Track track) {
    final artist = normalize(track.artist);
    final tags = track.genres.map(normalize).toSet();
    bool contains(List<String> values, String value) =>
        values.map(normalize).contains(value);
    bool intersects(List<String> values) =>
        values.map(normalize).any(tags.contains);
    return !contains(excludedArtists, artist) &&
        !excludedTrackIds.contains(track.id) &&
        !intersects(excludedGenres) &&
        (artists.isEmpty || contains(artists, artist)) &&
        (trackIds.isEmpty || trackIds.contains(track.id)) &&
        (genres.isEmpty || intersects(genres));
  }

  Map<String, Object> toJson() => {
    'artists': artists,
    'trackIds': trackIds,
    'genres': genres,
    'excludedArtists': excludedArtists,
    'excludedTrackIds': excludedTrackIds,
    'excludedGenres': excludedGenres,
  };
  factory DjFilters.fromJson(Map<String, dynamic> json) {
    List<String> values(String key) => List<String>.unmodifiable(
      (json[key] as List?)?.whereType<String>() ?? const <String>[],
    );
    return DjFilters(
      artists: values('artists'),
      trackIds: values('trackIds'),
      genres: values('genres'),
      excludedArtists: values('excludedArtists'),
      excludedTrackIds: values('excludedTrackIds'),
      excludedGenres: values('excludedGenres'),
    );
  }
}

class TrackRecommendation {
  const TrackRecommendation({
    required this.track,
    required this.reason,
    this.affinity,
  });

  final Track track;
  final String reason;

  /// Afinidad 0-1 con el perfil de gustos; null si no se calculó.
  final double? affinity;
}

String? strongestTasteArtist({
  required List<Track> library,
  required Set<String> favoriteIds,
  required List<MusicPlaylist> playlists,
  required List<Track> history,
}) {
  final byId = {for (final track in library) track.id: track};
  final scores = <String, double>{};
  final names = <String, String>{};
  String key(Track track) => track.artist.trim().toLowerCase();
  void add(Track track, double weight) {
    final artist = key(track);
    if (artist.isEmpty) return;
    names[artist] = track.artist.trim();
    scores.update(artist, (score) => score + weight, ifAbsent: () => weight);
  }

  for (final id in favoriteIds) {
    final track = byId[id];
    if (track != null) add(track, 4);
  }
  for (final id in playlists.expand((playlist) => playlist.trackIds).toSet()) {
    final track = byId[id];
    if (track != null) add(track, 1.5);
  }
  for (var i = 0; i < history.length; i++) {
    add(byId[history[i].id] ?? history[i], 2.5 / (1 + i / 4));
  }

  if (scores.isEmpty) return null;
  final strongest = scores.keys.toList()
    ..sort((a, b) {
      final scoreOrder = scores[b]!.compareTo(scores[a]!);
      return scoreOrder != 0 ? scoreOrder : a.compareTo(b);
    });
  return names[strongest.first];
}

/// Ranks the local library through ranker v2. There is no alphabetical
/// fallback: with no signals the v2 ranker returns a neutral, diverse library
/// mix, and the DJ panel asks the user to seed 3-5 artists.
List<TrackRecommendation> recommendTracks({
  required List<Track> library,
  required Set<String> favoriteIds,
  required List<MusicPlaylist> playlists,
  required List<Track> history,
  String? currentTrackId,
  int limit = 6,
  DjFilters filters = const DjFilters(),
  List<Track> disliked = const [],
  List<String> vetoedArtists = const [],
  List<String> seedArtists = const [],
  List<DjEvent> events = const [],
  DjRankerV2? ranker,
  ArtistGraph? graph,
}) {
  if (limit <= 0) return const [];
  final byId = {for (final track in library) track.id: track};
  final playlistIds = playlists.expand((playlist) => playlist.trackIds).toSet();
  final seedTracks = [
    for (final track in library)
      if (_matchesAnySeed(track.artist, seedArtists)) track,
  ];
  final candidates = <DjCandidate>[];
  var index = 0;
  for (final track in library) {
    if (!filters.permits(track) ||
        track.id == currentTrackId ||
        favoriteIds.contains(track.id) ||
        track.isPendingSpotifyMatch ||
        !(track.isLocal || track.pageUrl != null)) {
      continue;
    }
    candidates.add(
      DjCandidate(
        track,
        'De tu biblioteca',
        prior: 0.6 / (1 + index / 5),
        bucket: RecBucket.similar,
        library: true,
      ),
    );
    index++;
  }
  if (candidates.isEmpty) return const [];
  final engine = ranker ?? DjRankerV2(tagsOf: graph?.tagsOf);
  final stats = engine.tokenStats(library);
  final signals = DjTasteSignals(
    favorites: [for (final id in favoriteIds) ?byId[id], ...seedTracks],
    playlistTracks: [for (final id in playlistIds) ?byId[id]],
    history: completedHistory(history, events),
    plays: events,
    disliked: disliked,
    vetoedArtists: vetoedArtists,
  );
  final current = currentTrackId == null ? null : byId[currentTrackId];
  final ranked = [
    for (final candidate in candidates)
      DjV2Candidate(
        candidate,
        _localCoherence(candidate.track, signals, graph),
      ),
  ];
  final selected = engine.rank(
    candidates: ranked,
    profile: engine.profile(signals, stats, known: byId),
    tokenStats: stats,
    limit: limit,
    current: current,
    recentKeys: {
      for (final track in history.take(20)) ...recommendationTrackKeys(track),
    },
    blockedKeys: current == null ? const {} : recommendationTrackKeys(current),
    dislikedKeys: {
      for (final track in disliked) ...recommendationTrackKeys(track),
    },
    recentArtists: {for (final track in history.take(20)) track.artist},
    coherenceThreshold: 0,
    lambda: djMmrLambda,
    seed: 7,
  );
  return [
    for (final pick in selected.picks)
      TrackRecommendation(
        track: pick.track,
        reason: _localReason(pick.track, signals, playlistIds),
        affinity: ((pick.score.taste.clamp(-1.0, 1.0)) + 1) / 2,
      ),
  ];
}

bool _matchesAnySeed(String artist, List<String> seeds) {
  if (seeds.isEmpty) return false;
  final key = coherenceNorm(artist);
  return seeds.any((seed) => coherenceNorm(seed) == key);
}

CoherenceResult _localCoherence(
  Track track,
  DjTasteSignals signals,
  ArtistGraph? graph,
) {
  final seeds = [
    ...signals.favorites,
    ...signals.playlistTracks,
    ...signals.history.take(10),
  ];
  final ctx = CoherenceContext(
    artists: {for (final seed in seeds) seed.artist},
    genres: {
      for (final seed in seeds)
        ...seed.genres.map((genre) => genre.trim().toLowerCase()),
      ...?graph?.tagsOf(track.artist),
    },
  );
  return scoreCoherence(track, ctx, decade: djDecade(track));
}

String _localReason(
  Track track,
  DjTasteSignals signals,
  Set<String> playlistIds,
) {
  if (signals.isEmpty) return 'De tu biblioteca';
  final key = coherenceNorm(track.artist);
  final liked = signals.favorites.any(
    (favorite) => coherenceNorm(favorite.artist) == key,
  );
  if (liked) return 'Porque te gusta ${track.artist}';
  if (playlistIds.contains(track.id)) return 'Está en tus listas';
  if (signals.history.any((played) => coherenceNorm(played.artist) == key)) {
    return 'Por tu escucha reciente de ${track.artist}';
  }
  final genres = {
    for (final seed in [...signals.favorites, ...signals.playlistTracks])
      ...seed.genres.map((genre) => genre.trim().toLowerCase()),
  };
  if (genres.any(track.genres.map((g) => g.trim().toLowerCase()).contains)) {
    return 'Porque coincide con tus géneros favoritos';
  }
  return 'De tu biblioteca';
}
