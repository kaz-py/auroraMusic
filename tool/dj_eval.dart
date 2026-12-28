// ignore_for_file: avoid_print
// Offline DJ evaluation: prints v1 vs v2 hit-rate@20, vetoed/skipped share and
// diversity for a fixture or for a copy of a local app data directory.
//
//   dart run tool/dj_eval.dart --fixture test/fixtures/dj_eval.json
//   dart run tool/dj_eval.dart --data-dir ~/.local/share/aurora_music
//
// `--data-dir` reads `aurora.sqlite` and `shared_preferences.json` from that
// directory. The database is copied to a temporary file first, so the user's
// data is never opened for writing.
import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/bridge/api/database.dart';
import 'package:aurora_music/bridge/frb_generated.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/dj_eval.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';

Future<void> main(List<String> args) async {
  final fixturePath = _value(args, '--fixture');
  final dataDir = _value(args, '--data-dir');
  if (fixturePath == null && dataDir == null) {
    stderr.writeln(
      'Usage: dart run tool/dj_eval.dart --fixture <json> | --data-dir <dir>',
    );
    exitCode = 64;
    return;
  }
  await RustLib.init();
  DjEvalFixture fixture;
  if (fixturePath != null) {
    fixture = DjEvalFixture.fromJson(
      jsonDecode(File(fixturePath).readAsStringSync()) as Map<String, dynamic>,
    );
  } else {
    fixture = await _fixtureFromDataDir(Directory(dataDir!));
  }
  print(evaluateDjFixture(fixture));
  RustLib.dispose();
}

String? _value(List<String> args, String flag) {
  final index = args.indexOf(flag);
  if (index < 0 || index + 1 >= args.length) return null;
  return args[index + 1];
}

Future<DjEvalFixture> _fixtureFromDataDir(Directory directory) async {
  final databaseFile = File('${directory.path}/aurora.sqlite');
  if (!databaseFile.existsSync()) {
    throw StateError('No aurora.sqlite in ${directory.path}');
  }
  final temp = await Directory.systemTemp.createTemp('aurora_dj_eval_');
  final copy = File('${temp.path}/aurora.sqlite');
  await databaseFile.copy(copy.path);

  final engine = LibraryDb.open(path: copy.path);
  try {
    final tracks = [
      for (final raw in engine.readTracks())
        Track.fromJson(jsonDecode(raw) as Map<String, dynamic>),
    ];
    final favorites = engine.readFavorites();
    final historyIds = engine.readHistory();
    final prefs = _readPreferences(directory);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final events = (prefs['djEvents'] as List? ?? const [])
        .whereType<String>()
        .map(DjEvent.decode)
        .whereType<DjEvent>()
        .toList();
    final feedback = prefs['djFeedback'] is Map<String, dynamic>
        ? prefs['djFeedback'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final playlistIds = engine
        .readPlaylists()
        .expand(
          (row) => row.tracksJson.isNotEmpty
              ? (jsonDecode(row.tracksJson) as List).cast<String>()
              : const <String>[],
        )
        .toSet();
    return DjEvalFixture(
      nowMs: nowMs,
      tracks: [
        for (final track in tracks)
          DjEvalTrack(track: track, decade: _decade(track)),
      ],
      history: events.isNotEmpty
          ? [
              for (final event in events)
                DjEvalPlay(
                  trackId: event.trackId,
                  atMs: event.at.millisecondsSinceEpoch,
                  skip: event.signal == DjSignal.skip,
                  heardSeconds: event.heardSeconds,
                  fractionHeard: event.fractionHeard,
                ),
            ]
          : [
              // No DJ events (fresh install): use the DB order as plays.
              for (var i = 0; i < historyIds.length; i++)
                DjEvalPlay(
                  trackId: historyIds[i],
                  atMs: nowMs - i * 60 * 60 * 1000,
                  fractionHeard: 1,
                  heardSeconds: 200,
                ),
            ],
      favorites: favorites.toList(),
      playlist: playlistIds.toList(),
      dislikes: [
        for (final raw in (feedback['disliked'] as List? ?? const []))
          if (raw is Map<String, dynamic>) '${raw['id']}',
      ],
      vetoedArtists: [
        for (final raw in (feedback['vetoedArtists'] as List? ?? const []))
          '$raw',
      ],
    );
  } finally {
    engine.dispose();
    await temp.delete(recursive: true);
  }
}

Map<String, dynamic> _readPreferences(Directory directory) {
  for (final name in const [
    'shared_preferences.json',
    'shared_preferences.json.bak',
  ]) {
    final file = File('${directory.path}/$name');
    if (!file.existsSync()) continue;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }
  return const {};
}

int? _decade(Track track) {
  final text = '${track.genres.join(' ')} ${track.album ?? ''} ${track.title}'
      .toLowerCase();
  final year = RegExp(r'\b(19[5-9]\d|20[0-2]\d)\b').firstMatch(text);
  return year == null ? null : int.parse(year.group(1)!) ~/ 10 * 10;
}
