import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _u16(int value) => [value & 0xff, (value >> 8) & 0xff];

List<int> _u32(int value) => [
  value & 0xff,
  (value >> 8) & 0xff,
  (value >> 16) & 0xff,
  (value >> 24) & 0xff,
];

/// Minimal stored (uncompressed) ZIP writer for fixtures.
List<int> _storedZip(Map<String, String> files) {
  final local = BytesBuilder();
  final central = BytesBuilder();
  final offsets = <String, int>{};
  files.forEach((name, contents) {
    final data = utf8.encode(contents);
    final nameBytes = utf8.encode(name);
    offsets[name] = local.length;
    local
      ..add(_u32(0x04034b50))
      ..add(_u16(20))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u32(0))
      ..add(_u32(data.length))
      ..add(_u32(data.length))
      ..add(_u16(nameBytes.length))
      ..add(_u16(0))
      ..add(nameBytes)
      ..add(data);
  });
  files.forEach((name, contents) {
    final data = utf8.encode(contents);
    final nameBytes = utf8.encode(name);
    central
      ..add(_u32(0x02014b50))
      ..add(_u16(20))
      ..add(_u16(20))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u32(0))
      ..add(_u32(data.length))
      ..add(_u32(data.length))
      ..add(_u16(nameBytes.length))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u32(0))
      ..add(_u32(offsets[name]!))
      ..add(nameBytes);
  });
  final directoryOffset = local.length;
  final directorySize = central.length;
  local.add(central.takeBytes());
  local
    ..add(_u32(0x06054b50))
    ..add(_u16(0))
    ..add(_u16(0))
    ..add(_u16(files.length))
    ..add(_u16(files.length))
    ..add(_u32(directorySize))
    ..add(_u32(directoryOffset))
    ..add(_u16(0));
  return local.takeBytes();
}

const _libraryJson = '''
{
  "tracks": [
    {"artist": "Artist", "album": "Album", "track": "Song", "uri": "spotify:track:a"},
    {"artist": "Artist", "track": "No album", "uri": "spotify:track:b"},
    {"artist": "Host", "track": "Episode", "uri": "spotify:episode:x"}
  ],
  "albums": [
    {"artist": "Album Artist", "album": "Record", "uri": "spotify:album:al"}
  ],
  "artists": [
    {"name": "Followed Artist", "uri": "spotify:artist:ar"}
  ],
  "shows": [
    {"name": "Podcast", "uri": "spotify:show:sh"}
  ],
  "extra": {"ignored": true}
}
''';

const _playlistJson = '''
{
  "playlists": [
    {"name": "Road", "items": [
      {"track": {"trackName": "Song", "artistName": "Artist", "albumName": "Album", "trackUri": "spotify:track:a"}},
      {"track": {"trackName": "Episode", "artistName": "Host", "trackUri": "spotify:episode:x"}}
    ]}
  ]
}
''';

void main() {
  group('Spotify data export parser', () {
    test('reads liked songs, albums and artists from YourLibrary.json', () {
      final result = SpotifyImportParser.parse(_libraryJson, extension: 'json');

      expect(result.likedTracks, hasLength(2));
      expect(result.likedTracks.first.title, 'Song');
      expect(result.likedTracks.first.album, 'Album');
      expect(result.likedTracks.first.uri, 'spotify:track:a');
      expect(result.likedTracks.last.album, '');
      expect(result.albums.single.name, 'Record');
      expect(result.albums.single.artist, 'Album Artist');
      expect(result.artists.single.name, 'Followed Artist');
      // The episode and the show are counted as skipped, never imported.
      expect(result.skipped, 2);
      expect(result.isEmpty, isFalse);
    });

    test('reads Playlist1.json-style files', () {
      final result = SpotifyImportParser.parse(
        _playlistJson,
        extension: 'json',
      );
      expect(result.playlists.single.name, 'Road');
      expect(result.playlists.single.tracks, hasLength(1));
      expect(result.skipped, 1);
    });

    test('accepts a ZIP with YourLibrary.json and Playlist1.json', () {
      final zip = _storedZip({
        'YourLibrary.json': _libraryJson,
        'Playlist1.json': _playlistJson,
        'StreamingHistory.json': '[]',
      });

      final result = SpotifyImportParser.parseBytes(zip, extension: 'zip');

      expect(result.likedTracks, hasLength(2));
      expect(result.playlists.single.name, 'Road');
      expect(result.artists.single.name, 'Followed Artist');
    });

    test('tolerates missing keys and invalid entries', () {
      final result = SpotifyImportParser.parse(
        jsonEncode({
          'tracks': [
            {'track': 'Only title'},
            'not a map',
          ],
          'albums': [
            {'album': 'Only album name'},
          ],
        }),
        extension: 'json',
      );
      expect(result.likedTracks, isEmpty);
      expect(result.albums, isEmpty);
      expect(result.skipped, 3);
    });

    test('rejects malformed JSON and unknown JSON shapes', () {
      expect(
        () => SpotifyImportParser.parse('{bad json}', extension: 'json'),
        throwsFormatException,
      );
      expect(
        () => SpotifyImportParser.parse('{"nope": 1}', extension: 'json'),
        throwsFormatException,
      );
      expect(
        () => SpotifyImportParser.parseBytes(
          _storedZip({'YourLibrary.json': '{{'}),
          extension: 'zip',
        ),
        throwsFormatException,
      );
    });

    test('rejects files over 50 MB', () {
      expect(
        () => SpotifyImportParser.parseBytes(
          Uint8List(maxSpotifyImportBytes + 1),
          extension: 'json',
        ),
        throwsFormatException,
      );
    });

    test('rejects exports with more than 50k tracks', () {
      final buffer = StringBuffer('{"tracks":[');
      for (var i = 0; i < maxSpotifyImportTracks + 1; i++) {
        if (i > 0) buffer.write(',');
        buffer.write(
          '{"track":"Song $i","artist":"Artist","uri":"spotify:track:$i"}',
        );
      }
      buffer.write(']}');
      expect(
        () => SpotifyImportParser.parse(buffer.toString(), extension: 'json'),
        throwsFormatException,
      );
    });
  });
}
