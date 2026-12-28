import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/coherence.dart';
import 'package:aurora_music/features/dj/application/dj_types.dart';
import 'package:aurora_music/features/dj/application/reco_keys.dart';

bool permitsRecommendation(Track track, DjFeedback feedback) =>
    feedback.isEmpty || !feedback.excludes(track);

/// Negative feedback the user gave to the DJ, persisted with the rest of the
/// DJ preferences. Disliked tracks and vetoed artists are excluded forever;
/// [vetoRows] is the shape a future `vetoes` sync kind will upload.
class DjFeedback {
  const DjFeedback({this.disliked = const [], this.vetoedArtists = const []});

  static const empty = DjFeedback();
  static const maxDisliked = 200;
  static const syncKind = 'vetoes';

  /// Track snapshots, newest first.
  final List<Track> disliked;

  /// Artist names as the user saw them (for display and undo).
  final List<String> vetoedArtists;

  bool get isEmpty => disliked.isEmpty && vetoedArtists.isEmpty;

  Set<String> get dislikedKeys => {
    for (final track in disliked) ...recommendationTrackKeys(track),
  };

  Set<String> get vetoedArtistKeys => {
    for (final artist in vetoedArtists)
      for (final name in djArtists(artist))
        if (coherenceNorm(name).isNotEmpty) coherenceNorm(name),
  };

  bool isDisliked(Track track) =>
      recommendationTrackKeys(track).any(dislikedKeys.contains);

  bool isArtistVetoed(String artist) => djArtists(
    artist,
  ).any((name) => vetoedArtistKeys.contains(coherenceNorm(name)));

  /// True when the track must never be recommended again.
  bool excludes(Track track) =>
      isDisliked(track) || isArtistVetoed(track.artist);

  DjFeedback withDislike(Track track) {
    if (isDisliked(track)) return this;
    return DjFeedback(
      disliked: [track, ...disliked].take(maxDisliked).toList(),
      vetoedArtists: vetoedArtists,
    );
  }

  DjFeedback withoutDislike(Track track) => DjFeedback(
    disliked: [
      for (final candidate in disliked)
        if (!recommendationTracksMatch(candidate, track)) candidate,
    ],
    vetoedArtists: vetoedArtists,
  );

  DjFeedback withArtistVeto(String artist) {
    final name = artist.trim();
    if (name.isEmpty || isArtistVetoed(name)) return this;
    return DjFeedback(
      disliked: disliked,
      vetoedArtists: [...vetoedArtists, name],
    );
  }

  DjFeedback withoutArtistVeto(String artist) {
    final keys = {for (final name in djArtists(artist)) coherenceNorm(name)};
    return DjFeedback(
      disliked: disliked,
      vetoedArtists: [
        for (final candidate in vetoedArtists)
          if (!djArtists(
            candidate,
          ).any((name) => keys.contains(coherenceNorm(name))))
            candidate,
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'disliked': [for (final track in disliked) track.toJson()],
    'vetoedArtists': vetoedArtists,
  };

  factory DjFeedback.fromJson(Map<String, dynamic> json) => DjFeedback(
    disliked: [
      for (final raw in (json['disliked'] as List? ?? const []))
        if (raw is Map<String, dynamic>) Track.fromJson(raw),
    ],
    vetoedArtists: [
      for (final raw in (json['vetoedArtists'] as List? ?? const []))
        if (raw is String && raw.trim().isNotEmpty) raw.trim(),
    ],
  );

  /// Rows for a future `vetoes` sync kind: one per disliked track/artist.
  List<Map<String, Object?>> vetoRows() => [
    for (final track in disliked)
      {
        'kind': syncKind,
        'type': 'track',
        'track_id': track.id,
        'artist': track.artist,
        'title': track.title,
      },
    for (final artist in vetoedArtists)
      {'kind': syncKind, 'type': 'artist', 'artist': artist},
  ];
}
