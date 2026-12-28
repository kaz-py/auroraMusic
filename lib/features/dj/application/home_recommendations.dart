import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';

/// YouTube radio of one video (InnerTube `next`).
typedef RelatedTracks = Future<List<Track>> Function(String videoId);

/// Recommendations of the Home page: new songs taken from the YouTube radio of
/// what the user likes and ranked by the DJ engine with the local profile.
///
/// Lives as long as the app, so revisiting Home reuses the last result. Nothing
/// runs until [ensureFresh] or [refresh] is called.
class HomeRecommendations extends ChangeNotifier {
  HomeRecommendations(
    this.app, {
    this.related,
    DateTime Function()? now,
    this.maxAge = const Duration(hours: 3),
    this.retryAfter = const Duration(minutes: 5),
    this.timeout = const Duration(seconds: 8),
  }) : _now = now ?? DateTime.now;

  final AppController app;

  /// Null when the source has no radio; the search of the strongest taste
  /// artist is used instead.
  final RelatedTracks? related;
  final DateTime Function() _now;
  final Duration maxAge, retryAfter, timeout;

  static const maxItems = 14;
  static const _maxSeeds = 3;
  static const _rankLimit = 30;

  List<Track> _items = const [];
  DateTime? _loadedAt, _failedAt;
  String? _tasteKey;
  bool _loading = false;
  bool _failed = false;
  bool _disposed = false;

  bool get loading => _loading;

  /// The last attempt could not reach the provider; [items] keeps the previous
  /// result, if any.
  bool get failed => _failed;

  /// True once an attempt has finished, successfully or not.
  bool get attempted => _loadedAt != null || _failedAt != null;

  /// Last result, honouring the filters and vetoes in force now.
  List<Track> get items {
    final blocked = _blockedKeys();
    final vetoed = {for (final a in app.vetoedArtists) DjFilters.normalize(a)};
    return [
      for (final track in _items)
        if (app.djFilters.permits(track) &&
            !vetoed.contains(DjFilters.normalize(track.artist)) &&
            !recommendationTrackKeys(track).any(blocked.contains))
          track,
    ];
  }

  /// Loads only when there is nothing recent to show.
  Future<void> ensureFresh() async {
    if (_loading || _disposed) return;
    final now = _now();
    final failedAt = _failedAt;
    if (failedAt != null) {
      if (now.difference(failedAt) < retryAfter) return;
    } else if (_loadedAt case final loadedAt?) {
      final stale = now.difference(loadedAt) >= maxAge;
      // An empty result is retried as soon as the user has new taste signals.
      final newTaste = _items.isEmpty && _tasteKey != _currentTasteKey();
      if (!stale && !newTaste) return;
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    _loading = true;
    _failed = false;
    _changed();
    final tasteKey = _currentTasteKey();
    try {
      final result = await _load();
      _items = result;
      _tasteKey = tasteKey;
      _loadedAt = _now();
      _failedAt = null;
    } catch (_) {
      _failed = true;
      _failedAt = _now();
    } finally {
      _loading = false;
      _changed();
    }
  }

  Future<List<Track>> _load() async {
    final candidates = await _candidates();
    if (candidates.isEmpty || _disposed) return const [];
    final picks = await app.suggestionsApi.getSuggestions(
      SessionContext(
        participants: [ParticipantTaste('home', app.selfTaste.profile)],
        mode: app.djMode,
        library: app.tracks,
        extraCandidates: candidates,
        filters: app.djFilters,
        dislikedKeys: _blockedKeys(),
        limit: _rankLimit,
        // A preview: it must not consume the DJ's anti-repetition memory.
        remember: false,
      ),
    );
    final known = {
      for (final track in [...app.tracks, ...app.recentTracks])
        ...recommendationTrackKeys(track),
    };
    return [
      for (final pick in picks)
        if (!recommendationTrackKeys(pick.track).any(known.contains))
          pick.track,
    ].take(maxItems).toList();
  }

  /// Throws when every request to the provider fails.
  Future<List<DjCandidate>> _candidates() async {
    final radio = related;
    final seeds = radio == null ? const <String>[] : _seedVideoIds();
    final List<Future<List<Track>>> requests;
    if (seeds.isNotEmpty) {
      requests = [for (final id in seeds) radio!(id).timeout(timeout)];
    } else {
      final artist = strongestTasteArtist(
        library: app.tracks,
        favoriteIds: app.favoriteIds,
        playlists: app.playlists,
        history: app.recentTracks,
      );
      if (artist == null) return const [];
      requests = [
        app.source.search('$artist songs', limit: _rankLimit).timeout(timeout),
      ];
    }
    Object? error;
    var answered = false;
    final lists = await Future.wait([
      for (final request in requests)
        request.then(
          (tracks) {
            answered = true;
            return tracks;
          },
          onError: (Object e) {
            error = e;
            return const <Track>[];
          },
        ),
    ]);
    if (!answered && error != null) throw error!;
    return [
      for (final list in lists)
        for (var i = 0; i < list.length; i++)
          DjCandidate(
            list[i],
            'Radio de YouTube',
            prior: 0.5 / (1 + i / 5),
            bucket: RecBucket.radio,
          ),
    ];
  }

  /// Recent plays first, then favorites; one video per artist.
  List<String> _seedVideoIds() {
    final byId = {for (final track in app.tracks) track.id: track};
    final ids = <String>[];
    final artists = <String>{};
    for (final track in [
      ...app.recentTracks,
      for (final id in app.favoriteIds) ?byId[id],
    ]) {
      final video = _videoId(track);
      if (video == null || !artists.add(DjFilters.normalize(track.artist))) {
        continue;
      }
      ids.add(video);
      if (ids.length == _maxSeeds) break;
    }
    return ids;
  }

  static String? _videoId(Track track) {
    for (final key in recommendationTrackKeys(track)) {
      if (key.startsWith('youtube:')) return key.substring('youtube:'.length);
    }
    return track.id.startsWith('yt:') ? track.id.substring(3) : null;
  }

  Set<String> _blockedKeys() => {
    for (final track in app.dislikedTracks) ...recommendationTrackKeys(track),
  };

  String _currentTasteKey() => [
    ...app.favoriteIds.toList()..sort(),
    '|',
    ...app.recentTracks.map((t) => t.id),
    '|',
    app.tracks.length,
  ].join(',');

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
