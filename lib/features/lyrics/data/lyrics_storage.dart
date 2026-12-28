import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_match.dart';

/// Hashed storage name for a track id (the raw id may be a file path).
String lyricsHash(String id) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(id)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Normalized cache key: hash plus title/artist, never the raw id.
String lyricsCacheKey(Track track) =>
    '${lyricsHash(track.id)}:${normalizeLyricsKey('${track.artist}${track.title}')}';

File lyricsCacheFile(Track track, Directory root) =>
    File(p.join(root.path, 'lyrics', '${lyricsHash(track.id)}.json'));
