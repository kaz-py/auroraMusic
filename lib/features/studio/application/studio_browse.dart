/// What the Studio library browser lists: a local filter while typing and the
/// remote search on submit.
library;

import 'package:flutter/foundation.dart';

import 'package:aurora_music/core/models.dart';

/// The collections the browser can be narrowed to.
enum StudioSource { all, library, downloads, playlists }

/// Where a track loaded into a deck comes from.
enum StudioOrigin { library, downloads, youtubeMusic }

StudioOrigin studioOrigin(Track track, Iterable<Track> library) {
  if (track.localPath != null) return StudioOrigin.downloads;
  return library.any((t) => t.id == track.id)
      ? StudioOrigin.library
      : StudioOrigin.youtubeMusic;
}

class StudioBrowse extends ChangeNotifier {
  StudioBrowse({required this.library, this.search, this.playlists});

  final List<Track> Function() library;
  final Future<List<Track>> Function(String query)? search;
  final List<MusicPlaylist> Function()? playlists;

  String _query = '';
  List<Track>? _results;
  StudioSource _source = StudioSource.all;
  bool _searching = false;
  bool _disposed = false;
  String? _error;

  StudioSource get source => _source;
  bool get searching => _searching;
  String? get error => _error;

  /// Remote results replace the library only in [StudioSource.all].
  List<Track> get visible {
    final results = _results;
    if (_source == StudioSource.all && results != null) return results;
    return _filter(_collection(), _query);
  }

  List<Track> _collection() {
    final tracks = library();
    switch (_source) {
      case StudioSource.all || StudioSource.library:
        return tracks.where((track) => track.inLibrary).toList();
      case StudioSource.downloads:
        return [
          for (final track in tracks)
            if (track.localPath != null) track,
        ];
      case StudioSource.playlists:
        final ids = {
          for (final list in playlists?.call() ?? const <MusicPlaylist>[])
            ...list.trackIds,
        };
        return [
          for (final track in tracks)
            if (ids.contains(track.id)) track,
        ];
    }
  }

  /// The text changed: drop remote results and filter locally.
  void edit(String text) {
    _query = text.trim();
    _results = null;
    _error = null;
    _notify();
  }

  void select(StudioSource source) {
    _source = source;
    _notify();
  }

  Future<void> submit(String text) async {
    _query = text.trim();
    _error = null;
    final remote = search;
    final query = _query;
    if (query.isEmpty || remote == null) {
      _results = null;
      _notify();
      return;
    }
    _source = StudioSource.all;
    _searching = true;
    _notify();
    try {
      final results = await remote(query);
      if (_query == query) _results = results;
    } catch (exception) {
      if (_query == query) {
        _results = const [];
        _error = exception.toString().replaceFirst(
          RegExp(r'^(Exception|StateError|Bad state):\s*'),
          '',
        );
      }
    } finally {
      _searching = false;
      _notify();
    }
  }

  static List<Track> _filter(List<Track> tracks, String query) {
    if (query.isEmpty) return tracks;
    final needle = query.toLowerCase();
    return [
      for (final track in tracks)
        if (track.title.toLowerCase().contains(needle) ||
            track.artist.toLowerCase().contains(needle))
          track,
    ];
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
