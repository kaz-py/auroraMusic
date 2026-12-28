import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_models.dart';
import 'package:aurora_music/features/lyrics/data/lyrics_storage.dart';

/// Per-track timing corrections stored in `lyrics/adjust.json`.
class LyricsAdjustStore {
  File _file(Directory root) =>
      File(p.join(root.path, 'lyrics', 'adjust.json'));

  /// Saved adjustment for [track] (by duration or measured from the audio).
  Future<LyricsAdjust?> read(Track track, Directory root) async {
    try {
      // Synchronous: the file is small and this avoids async I/O.
      final j = jsonDecode(_file(root).readAsStringSync());
      final e = j is Map ? j[lyricsHash(track.id)] : null;
      return e is Map ? LyricsAdjust.fromJson(e) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(Track track, Directory root, LyricsAdjust adjust) async {
    final file = _file(root);
    Map<String, dynamic> all = {};
    try {
      final j = jsonDecode(await file.readAsString());
      if (j is Map<String, dynamic>) all = j;
    } catch (_) {}
    all[lyricsHash(track.id)] = adjust.toJson();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(all), flush: true);
    await temporary.rename(file.path);
  }
}
