import 'package:aurora_music/core/models.dart';

enum DjSignal { complete, skip }

/// One observed playback outcome. New events are stored as
/// `v2|kind|millis|heardSeconds|fraction|trackId|artist`; the legacy
/// `kind|millis|trackId|artist` form is still decoded.
class DjEvent {
  const DjEvent(
    this.signal,
    this.trackId,
    this.at, {
    this.artist = '',
    this.heardSeconds = 0,
    this.fractionHeard = 0,
  });
  final DjSignal signal;
  final String trackId;
  final DateTime at;

  /// Primary artist (needed for tracks that are not in the library).
  final String artist;

  /// Seconds actually played before the event.
  final double heardSeconds;

  /// Share of the track heard (0..1); mid-track skips keep their fraction.
  final double fractionHeard;

  static const _version = 'v2';

  String encode() => [
    _version,
    signal == DjSignal.skip ? 's' : 'c',
    '${at.millisecondsSinceEpoch}',
    heardSeconds.toStringAsFixed(1),
    fractionHeard.clamp(0.0, 1.0).toStringAsFixed(4),
    trackId,
    artist.replaceAll('|', ''),
  ].join('|');

  static DjEvent? decode(String value) {
    final parts = value.split('|');
    if (parts.isNotEmpty && parts.first == _version) {
      return _decodeV2(parts);
    }
    if (parts.length < 3 || (parts[0] != 's' && parts[0] != 'c')) return null;
    final millis = int.tryParse(parts[1]);
    // The artist (without «|») is always last; the id may contain «|».
    // Legacy format: exactly 3 parts, no artist.
    final legacy = parts.length == 3;
    final id = parts.sublist(2, legacy ? 3 : parts.length - 1).join('|');
    if (millis == null || id.isEmpty) return null;
    return DjEvent(
      parts[0] == 's' ? DjSignal.skip : DjSignal.complete,
      id,
      DateTime.fromMillisecondsSinceEpoch(millis),
      artist: legacy ? '' : parts.last,
    );
  }

  static DjEvent? _decodeV2(List<String> parts) {
    if (parts.length < 6 || (parts[1] != 's' && parts[1] != 'c')) return null;
    final millis = int.tryParse(parts[2]);
    final heard = double.tryParse(parts[3]);
    final fraction = double.tryParse(parts[4]);
    final id = parts.sublist(5, parts.length - 1).join('|');
    if (millis == null || heard == null || fraction == null || id.isEmpty) {
      return null;
    }
    return DjEvent(
      parts[1] == 's' ? DjSignal.skip : DjSignal.complete,
      id,
      DateTime.fromMillisecondsSinceEpoch(millis),
      artist: parts.last,
      heardSeconds: heard,
      fractionHeard: fraction.clamp(0.0, 1.0),
    );
  }
}

/// Raw, pre-embedding taste signals. Ranker v2 turns them into separate
/// positive and negative centroids; skipped plays never feed the positive one.
class DjTasteSignals {
  const DjTasteSignals({
    this.favorites = const [],
    this.playlistTracks = const [],
    this.history = const [],
    this.plays = const [],
    this.disliked = const [],
    this.vetoedArtists = const [],
  });

  final List<Track> favorites;
  final List<Track> playlistTracks;

  /// Completed tracks, most recent first. Skips are filtered out by the
  /// caller so they cannot count as positive history.
  final List<Track> history;
  final List<DjEvent> plays;
  final List<Track> disliked;
  final List<String> vetoedArtists;

  static const empty = DjTasteSignals();

  bool get isEmpty =>
      favorites.isEmpty &&
      playlistTracks.isEmpty &&
      history.isEmpty &&
      plays.isEmpty &&
      disliked.isEmpty &&
      vetoedArtists.isEmpty;

  DjTasteSignals copyWith({
    List<Track>? favorites,
    List<Track>? playlistTracks,
    List<Track>? history,
    List<DjEvent>? plays,
    List<Track>? disliked,
    List<String>? vetoedArtists,
  }) => DjTasteSignals(
    favorites: favorites ?? this.favorites,
    playlistTracks: playlistTracks ?? this.playlistTracks,
    history: history ?? this.history,
    plays: plays ?? this.plays,
    disliked: disliked ?? this.disliked,
    vetoedArtists: vetoedArtists ?? this.vetoedArtists,
  );

  /// Adds [other] after this one, dropping duplicate tracks and artists.
  DjTasteSignals merged(DjTasteSignals other) {
    Set<String> seenTracks(Iterable<Track> tracks) => {
      for (final track in tracks) track.id,
    };
    List<Track> unique(Iterable<Track> first, Iterable<Track> second) {
      final seen = seenTracks(first);
      return [
        ...first,
        for (final track in second)
          if (seen.add(track.id)) track,
      ];
    }

    return DjTasteSignals(
      favorites: unique(favorites, other.favorites),
      playlistTracks: unique(playlistTracks, other.playlistTracks),
      history: unique(history, other.history),
      plays: [...plays, ...other.plays],
      disliked: unique(disliked, other.disliked),
      vetoedArtists: [
        ...vetoedArtists,
        for (final artist in other.vetoedArtists)
          if (!vetoedArtists.contains(artist)) artist,
      ],
    );
  }
}

/// Positive history from recent plays: a track whose latest event is a skip
/// does not count as a completed listen.
List<Track> completedHistory(List<Track> recent, List<DjEvent> events) {
  if (events.isEmpty) return recent;
  final lastSignal = <String, DjSignal>{};
  for (final event in events) {
    lastSignal[event.trackId] = event.signal;
  }
  return [
    for (final track in recent)
      if (lastSignal[track.id] != DjSignal.skip) track,
  ];
}
