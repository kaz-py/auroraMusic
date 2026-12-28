/// State and actions of the Spotify import page, shared by every layout.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/import/application/spotify_import_history.dart';
import 'package:aurora_music/features/import/presentation/spotify_doubtful_dialog.dart';
import 'package:aurora_music/features/import/presentation/spotify_match_dialog.dart';

class SpotifyImportFlow extends ChangeNotifier {
  SpotifyImportFlow(this.controller)
    : _history = SpotifyImportHistory(controller.preferences);

  final AppController controller;
  final SpotifyImportHistory _history;
  final link = TextEditingController();

  SpotifyImportLinkInfo? _linkInfo;
  String? _notice;
  bool _busy = false;
  bool _disposed = false;

  SpotifyImportLinkInfo? get linkInfo => _linkInfo;
  String? get notice => _notice;
  bool get busy => _busy;
  SpotifyImportRecord? get lastImport => _history.read();

  /// Imported songs without a confident match yet.
  List<Track> get pending => [
    for (final track in controller.tracks)
      if (track.isPendingSpotifyMatch) track,
  ];

  Future<void> load() async {
    _linkInfo = await controller.lastSpotifyLink();
    _notify();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    _notice = null;
    _notify();
    try {
      await action();
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> pickArchive() => _run(() async {
    final result = await controller.pickSpotifyImport();
    if (result == null) return;
    final summary = await controller.importSpotifyData(result);
    if (summary == null) return;
    await _remember(result.sourceName ?? 'tu archivo', summary.trackCount);
    _notice =
        'Importadas ${summary.likedTracks} canciones que te gustan, '
        '${summary.playlists} listas, ${summary.artists} artistas y '
        '${summary.albums} álbumes. Emparejando con YouTube…';
  });

  Future<void> importLink() async {
    final text = link.text.trim();
    if (text.isEmpty) return;
    await _run(() async {
      final summary = await controller.importSpotifyLinkToLibrary(text);
      if (summary == null) return;
      final list = controller.playlists
          .where((p) => summary.playlistIds.contains(p.id))
          .firstOrNull;
      if (list != null) await _remember(list.name, summary.trackCount);
      if (!_disposed) link.clear();
      _notice = 'Lista importada. Emparejando sus canciones con YouTube…';
      await load();
    });
  }

  Future<void> reimport() => _run(() async {
    final result = await controller.reimportLastSpotifyLink();
    if (result == null) return;
    await _remember(result.playlistName, result.total);
    _notice = result.added == 0
        ? 'No hay canciones nuevas en «${result.playlistName}».'
        : 'Se añadieron ${result.added} canciones nuevas a '
              '«${result.playlistName}».';
  });

  Future<void> reviewDoubtful(BuildContext context) async {
    final tracks = pending;
    if (tracks.isEmpty) return;
    await SpotifyDoubtfulDialog.show(
      context,
      tracks: tracks,
      onSearch: controller.findSpotifyMatches,
      onSave: (track, match, {required play}) =>
          controller.matchSpotifyTrack(track.id, match, play: play),
    );
  }

  /// Picks the version of a single pending song.
  Future<void> choose(BuildContext context, Track track) =>
      SpotifyMatchDialog.show(
        context,
        track: track,
        onSearch: () => controller.findSpotifyMatches(track),
        onSave: (match, {required play}) =>
            controller.matchSpotifyTrack(track.id, match, play: play),
      );

  Future<void> _remember(String source, int count) => _history.write(
    SpotifyImportRecord(source: source, count: count, at: DateTime.now()),
  );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    link.dispose();
    super.dispose();
  }
}
