import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aurora_music/bridge/api/dj.dart' as rust;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/dj_types.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';

export 'package:aurora_music/features/dj/application/dj_signals.dart'
    show DjEvent, DjSignal;
export 'package:aurora_music/features/dj/application/dj_types.dart';

rust.DjTrack _rustTrack(Track track) => rust.DjTrack(
  artist: track.artist,
  title: track.title,
  album: track.album,
  genres: track.genres,
);

/// Local taste model: feature-hashed track vectors, a time-decayed profile
/// built from observed signals, and an MMR ranker. El cálculo vive en
/// `rust/crates/aurora_ai_dj`; aquí quedan los envoltorios y las constantes.
const djUpcomingTarget = 20;
const djRefillThreshold = 5;
const djMaxEvents = 500;
const djSearchesPerRefill = 2;

// Weights of the ranking score (documented in docs/dj.md).
const djTasteWeight = 0.55;
const djPriorWeight = 0.25;
const djContinuityWeight = 0.20;
const djRecentPenalty = 0.35;
const djSkippedArtistPenalty = 0.30;

/// Weight of artist coherence in the v1 relevance score (kept for the
/// compatibility helper `rankDjCandidates`; v2 uses its own Rust weights).
const djCoherenceWeight = 1.2;

/// Ajustes del usuario: diversidad = 1 - lambda de MMR (0 = solo relevancia,
/// por defecto 0,3 = comportamiento histórico) y enfriamiento de artistas.

/// Afinidad 0-1 de una pista con el perfil: `relevancia / máximo posible`.
/// El máximo suma solo los términos presentes (gusto siempre; prior si se da
/// [prior]; continuidad si hay [current]), así que 1 = coincidencia perfecta.
/// Se recorta a [0, 1]; con perfil vacío devuelve null (no hay gustos).
double? djAffinity({
  required List<double> profile,
  required Track track,
  Track? current,
  double? prior,
  double bonus = 0,
}) {
  if (profile.every((v) => v == 0)) return null;
  final vector = embedDjTrack(track);
  var score = djTasteWeight * djCosine(profile, vector) + bonus;
  var max = djTasteWeight;
  if (prior != null) {
    score += djPriorWeight * prior;
    max += djPriorWeight;
  }
  if (current != null) {
    score += djContinuityWeight * djCosine(embedDjTrack(current), vector);
    max += djContinuityWeight;
  }
  return (score / max).clamp(0.0, 1.0);
}

/// Number of tracks the DJ should append: refill below [djRefillThreshold]
/// upcoming tracks (or when [force]d) up to [djUpcomingTarget].
int djRefillCount(int upcoming, {bool force = false}) =>
    force || upcoming < djRefillThreshold
    ? math.max(0, djUpcomingTarget - upcoming)
    : 0;

/// Weighted sparse features of a track before hashing (insertion order kept).
Map<String, double> djTrackFeatures(Track track) => {
  for (final feature in rust.djTrackFeatures(track: _rustTrack(track)))
    feature.key: feature.weight,
};

Float32List djHashFeatures(Map<String, double> features) => rust.djHashFeatures(
  features: [
    for (final entry in features.entries)
      rust.DjFeature(key: entry.key, weight: entry.value),
  ],
);

/// Skip = advanced manually before 30 s or 30% of the track.
bool djIsSkip(Duration position, Duration duration) =>
    position < const Duration(seconds: 30) ||
    (duration > Duration.zero &&
        position.inMilliseconds < duration.inMilliseconds * 0.3);

class TasteProfile {
  const TasteProfile(this.vector, this.features, {this.signals});
  final Float32List vector;

  /// Unhashed feature weights, used to build discovery queries.
  final Map<String, double> features;

  /// Raw (pre-embedding) signals. Ranker v2 rebuilds its own positive and
  /// negative centroids from them so tags, skips and vetoes are honoured.
  final DjTasteSignals? signals;

  bool get isEmpty => vector.every((value) => value == 0);
}

/// Time-decayed weighted sum of real signals. Favorites and playlists have
/// no timestamp, so they are not decayed; events decay with [halfLife].
TasteProfile buildTasteProfile({
  required List<Track> favorites,
  required List<Track> playlistTracks,
  required List<Track> history,
  required List<DjEvent> events,
  required Map<String, Track> known,
  required DateTime now,
  Duration halfLife = const Duration(days: 14),
  List<Track> disliked = const [],
  List<String> vetoedArtists = const [],
}) {
  final resolved = <rust.DjEventInput>[];
  for (final event in events) {
    final track = known[event.trackId];
    if (track == null) continue;
    resolved.add(
      rust.DjEventInput(
        track: _rustTrack(track),
        skip: event.signal == DjSignal.skip,
        atMs: event.at.millisecondsSinceEpoch,
      ),
    );
  }
  final positiveHistory = completedHistory(history, events);
  final profile = rust.djBuildTasteProfile(
    favorites: [for (final track in favorites) _rustTrack(track)],
    playlistTracks: [for (final track in playlistTracks) _rustTrack(track)],
    history: [for (final track in positiveHistory) _rustTrack(track)],
    events: resolved,
    nowMs: now.millisecondsSinceEpoch,
    halfLifeMinutes: halfLife.inMinutes,
  );
  return TasteProfile(
    profile.vector,
    {for (final feature in profile.features) feature.key: feature.weight},
    signals: DjTasteSignals(
      favorites: favorites,
      playlistTracks: playlistTracks,
      history: positiveHistory,
      plays: events,
      disliked: disliked,
      vetoedArtists: vetoedArtists,
    ),
  );
}

typedef DjQuery = ({String query, String reason});

/// Discovery searches built from the strongest positive profile features,
/// interleaving artists, genres and albums; [used] keeps refills varied.
/// [neighbors] (artistas afines) van primero si no son ya del perfil ni de
/// [skippedArtists].
List<DjQuery> djDiscoveryQueries(
  TasteProfile profile, {
  Set<String> used = const {},
  int max = djSearchesPerRefill,
  Track? fallback,
  List<String> neighbors = const [],
  Set<String> skippedArtists = const {},
}) {
  List<String> top(String prefix, int count) {
    final entries =
        profile.features.entries
            .where((e) => e.key.startsWith(prefix) && e.value > 0)
            .toList()
          ..sort((a, b) {
            final order = b.value.compareTo(a.value);
            return order != 0 ? order : a.key.compareTo(b.key);
          });
    return entries
        .take(count)
        .map((e) => e.key.substring(prefix.length))
        .toList();
  }

  final artists = top('a:', 6), genres = top('g:', 3), albums = top('al:', 2);
  final options = <DjQuery>[];
  final known = {
    for (final k in profile.features.keys)
      if (k.startsWith('a:')) coherenceNorm(k.substring(2)),
    for (final a in skippedArtists) coherenceNorm(a),
  };
  for (final n in neighbors) {
    if (n.isEmpty ||
        isGenericArtistName(n) ||
        known.contains(coherenceNorm(n))) {
      continue;
    }
    options.add((query: '$n songs', reason: 'Artista afín a lo que escuchas'));
  }
  for (var i = 0; i < 6; i++) {
    if (i < artists.length) {
      options.add((
        query: '${artists[i]} songs',
        reason: 'Porque escuchas a ${artists[i]}',
      ));
    }
    if (i < genres.length) {
      options.add((
        query: '${genres[i]} music',
        reason: 'Por tu gusto por ${genres[i]}',
      ));
    }
    if (i < albums.length) {
      options.add((query: albums[i], reason: 'Parecido a tus favoritos'));
    }
  }
  if (options.isEmpty && fallback != null && fallback.artist.isNotEmpty) {
    options.add((
      query: '${fallback.artist} songs',
      reason: 'Porque escuchaste ${fallback.title}',
    ));
  }
  return options.where((o) => !used.contains(o.query)).take(max).toList();
}

/// Ranks candidates by taste, continuity and source prior, minus penalties,
/// then picks greedily with MMR (λ = [lambda]) under an artist cooldown:
/// never the same artist back-to-back and at most two per ten tracks.
/// Con [coherence], lo no relacionado con la semilla (bajo
/// [djRelatedThreshold]) solo entra si falta relacionado, y la coherencia
/// suma a la relevancia; [graph] aporta etiquetas de género por artista.
List<TrackRecommendation> rankDjCandidates({
  required List<DjCandidate> candidates,
  required List<double> profile,
  required int limit,
  Track? current,
  Set<String> blockedKeys = const {},
  Set<String> recentKeys = const {},
  Set<String> skippedArtists = const {},
  List<Track> queueTail = const [],
  DjFilters filters = const DjFilters(),
  double lambda = djMmrLambda,
  bool artistCooldown = true, // false: permite el mismo artista seguido
  double Function(Track track)? adjust, // sesgo de modo (dj_modes.dart)
  Set<String> heardKeys = const {}, // claves de lo ya oído (biblioteca)
  double? heardShare, // cuota de ya oídas por tanda; null = sin cuota
  CoherenceContext? coherence,
  ArtistGraph? graph,
}) {
  if (limit <= 0) return const [];
  // Dart conserva los filtros que dependen de la app y la puerta de coherencia
  // (coherence.dart, fase 7); Rust deduplica por clave, puntúa y elige (MMR).
  final permitted = <DjCandidate>[
    for (final candidate in candidates)
      if (filters.permits(candidate.track) &&
          !candidate.track.isPendingSpotifyMatch &&
          (candidate.track.isLocal || candidate.track.pageUrl != null))
        candidate,
  ];
  final keysOf = {
    for (final candidate in permitted)
      candidate: recommendationTrackKeys(candidate.track),
  };
  var chosen = permitted;
  final bonus = <DjCandidate, double>{};
  if (coherence != null && !coherence.isEmpty && permitted.isNotEmpty) {
    // Misma deduplicación previa que hace Rust: prior descendente y claves ya vistas.
    final order = List.generate(permitted.length, (i) => i)
      ..sort((a, b) {
        final byPrior = permitted[b].prior.compareTo(permitted[a].prior);
        return byPrior != 0 ? byPrior : a.compareTo(b);
      });
    final seen = <String>{...blockedKeys};
    final pool = <DjCandidate>[];
    final cohOf = <DjCandidate, CoherenceResult>{};
    for (final index in order) {
      final candidate = permitted[index];
      final keys = keysOf[candidate]!;
      if (keys.any(seen.contains)) continue;
      seen.addAll(keys);
      pool.add(candidate);
      cohOf[candidate] = scoreCoherence(
        candidate.track,
        coherence,
        decade: djDecade(candidate.track),
        genres: graph?.tagsOf(djPrimaryArtist(candidate.track)) ?? const [],
      );
    }
    final artistsSoFar = [
      if (current != null && queueTail.isEmpty) djPrimaryArtist(current),
      ...queueTail.map(djPrimaryArtist),
    ];
    final window = artistsSoFar.length > 9
        ? artistsSoFar.sublist(artistsSoFar.length - 9)
        : artistsSoFar;
    // Misma puerta que el motor: relacionado primero, lo demás para completar.
    final gate = coherenceGate(
      pool,
      result: (candidate) => cohOf[candidate]!,
      artist: (candidate) => djPrimaryArtist(candidate.track),
      limit: limit,
      lastResort: (candidate) => candidate.bucket == RecBucket.discovery,
      // El enfriamiento admite dos por cada diez pistas.
      artistCap: artistCooldown ? math.max(1, (limit * 0.2).ceil()) : limit,
      // Mismas apariciones que bloquea allowed(): ventana de las últimas 9.
      used: artistCooldown
          ? {
              for (final a in window.toSet())
                a: window.where((x) => x == a).length,
            }
          : const {},
    );
    chosen = gate.kept;
    for (final candidate in chosen) {
      bonus[candidate] = djCoherenceWeight * (cohOf[candidate]!.score - 0.5);
    }
  }
  final picks = rust.djRankCandidates(
    request: rust.DjRankRequest(
      candidates: [
        for (final candidate in chosen)
          rust.DjRankCandidate(
            track: _rustTrack(candidate.track),
            prior: candidate.prior,
            keys: keysOf[candidate]!.toList(),
            adjust: adjust?.call(candidate.track) ?? 0.0,
            coherenceBonus: bonus[candidate] ?? 0.0,
          ),
      ],
      profile: profile is Float64List ? profile : Float64List.fromList(profile),
      limit: limit,
      current: current == null ? null : _rustTrack(current),
      blockedKeys: blockedKeys.toList(),
      recentKeys: recentKeys.toList(),
      skippedArtists: skippedArtists.toList(),
      queueTailArtists: [for (final track in queueTail) track.artist],
      lambda: lambda,
      artistCooldown: artistCooldown,
      heardKeys: heardKeys.toList(),
      heardShare: heardShare,
    ),
  );
  return [
    for (final pick in picks)
      TrackRecommendation(
        track: chosen[pick.index].track,
        reason: chosen[pick.index].reason,
        // Relevancia (suma ponderada, máximo teórico 1) recortada a 0-1.
        affinity: pick.affinity,
      ),
  ];
}
