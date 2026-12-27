import 'dart:typed_data';

import 'package:aurora_music/bridge/api/dj.dart' as rust;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/dj/application/dj_types.dart';

/// Dimensions of the v2 embedding (`VECTOR_DIMS_V2` in Rust).
const djVectorDimsV2 = 1024;

/// Optional tag provider (FMTracker / artist-graph genres) for one artist.
typedef DjTagsOf = List<String> Function(String artist);

rust.DjTrack _rustTrack(Track track) => rust.DjTrack(
  artist: track.artist,
  title: track.title,
  album: track.album,
  genres: track.genres,
);

/// Converts a track to the v2 input, adding external tags and its decade.
rust.DjTrackInputV2 djTrackInputV2(
  Track track, {
  DjTagsOf? tagsOf,
  List<String> tags = const [],
}) => rust.DjTrackInputV2(
  track: _rustTrack(track),
  tags: [...tags, ...?tagsOf?.call(track.artist)],
  decade: djDecade(track),
);

/// Builds and caches the v2 title-token statistics for one library instance.
/// The cache is invalidated when the list object or its length changes.
class DjTokenStatsCache {
  List<Track>? _library;
  int _length = -1;
  int _idsHash = 0;
  rust.DjTokenStatsV2? _stats;

  rust.DjTokenStatsV2 statsFor(List<Track> library, {DjTagsOf? tagsOf}) {
    final idsHash = Object.hashAll(library.map((track) => track.id));
    if (identical(_library, library) &&
        _length == library.length &&
        _idsHash == idsHash &&
        _stats != null) {
      return _stats!;
    }
    final stats = rust.djBuildTokenStatsV2(
      tracks: [
        for (final track in library) djTrackInputV2(track, tagsOf: tagsOf),
      ],
    );
    _library = library;
    _length = library.length;
    _idsHash = idsHash;
    _stats = stats;
    return stats;
  }

  /// Forces a rebuild on the next request (library edited in place).
  void invalidate() {
    _library = null;
    _stats = null;
  }
}

/// Builds the v2 positive/negative profile from raw signals.
rust.DjTasteProfileV2 buildDjProfileV2(
  DjTasteSignals signals,
  rust.DjTokenStatsV2 stats, {
  required Map<String, Track> known,
  DjTagsOf? tagsOf,
  DateTime? now,
}) {
  rust.DjTrackInputV2 input(Track track) =>
      djTrackInputV2(track, tagsOf: tagsOf);
  final plays = <rust.DjPlayEventV2>[];
  for (final event in signals.plays) {
    final track = known[event.trackId];
    if (track == null) continue;
    final complete = event.signal == DjSignal.complete;
    final fraction = complete
        ? 1.0
        : event.fractionHeard.clamp(0.0, 1.0).toDouble();
    final heard = event.heardSeconds > 0
        ? event.heardSeconds
        : track.duration.inMilliseconds / 1000 * fraction;
    plays.add(
      rust.DjPlayEventV2(
        track: input(track),
        atMs: event.at.millisecondsSinceEpoch,
        skip: !complete,
        heardSeconds: heard,
        fractionHeard: fraction,
      ),
    );
  }
  return rust.djBuildTasteProfileV2(
    signals: rust.DjTasteSignalsV2(
      favorites: [for (final track in signals.favorites) input(track)],
      playlistTracks: [
        for (final track in signals.playlistTracks) input(track),
      ],
      history: [for (final track in signals.history) input(track)],
      plays: plays,
      disliked: [for (final track in signals.disliked) input(track)],
      vetoedArtists: signals.vetoedArtists,
      nowMs: (now ?? DateTime.now()).millisecondsSinceEpoch,
    ),
    tokenStats: stats,
  );
}

/// Weighted average of v2 profiles (Jam participants, several devices).
rust.DjTasteProfileV2 combineDjProfilesV2(
  List<({rust.DjTasteProfileV2 profile, double weight})> parts,
) {
  final positive = Float32List(djVectorDimsV2);
  final negative = Float32List(djVectorDimsV2);
  final vector = Float32List(djVectorDimsV2);
  final vetoed = <String>[];
  var positiveMass = 0.0, negativeMass = 0.0;
  for (final part in parts) {
    if (part.weight <= 0) continue;
    for (var i = 0; i < djVectorDimsV2; i++) {
      positive[i] += part.weight * part.profile.positive[i];
      negative[i] += part.weight * part.profile.negative[i];
      vector[i] += part.weight * part.profile.vector[i];
    }
    positiveMass += part.profile.positiveMass;
    negativeMass += part.profile.negativeMass;
    for (final artist in part.profile.vetoedArtists) {
      if (!vetoed.contains(artist)) vetoed.add(artist);
    }
  }
  return rust.DjTasteProfileV2(
    positive: djNormalize(positive),
    negative: djNormalize(negative),
    vector: djNormalize(vector),
    vetoedArtists: vetoed,
    positiveMass: positiveMass,
    negativeMass: negativeMass,
  );
}

/// Empty v2 profile (no signals at all).
rust.DjTasteProfileV2 emptyDjProfileV2() => rust.DjTasteProfileV2(
  positive: Float32List(djVectorDimsV2),
  negative: Float32List(djVectorDimsV2),
  vector: Float32List(djVectorDimsV2),
  vetoedArtists: const [],
  positiveMass: 0,
  negativeMass: 0,
);

/// L2-normalized v2 embedding of one track.
Float32List embedDjTrackV2(
  Track track,
  rust.DjTokenStatsV2 stats, {
  DjTagsOf? tagsOf,
}) => rust.djEmbedTrackV2(
  track: djTrackInputV2(track, tagsOf: tagsOf),
  tokenStats: stats,
);
