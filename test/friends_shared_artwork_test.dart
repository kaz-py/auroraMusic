import 'package:aurora_music/features/friends/application/friends_service.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _shared(String? artwork) => {
  'id': 'abc',
  'title': 'Song',
  'artist': 'Band',
  'artworkUrl': artwork,
};

void main() {
  test(
    'shared audio cannot point at arbitrary URLs, files or malformed IDs',
    () {
      for (final value in [
        'https://localhost',
        '../secret',
        'bad&v=12345',
        42,
        ['x'],
      ]) {
        final song = trackFromShared({
          ..._shared(null),
          'videoId': value,
          'pageUrl': 'https://127.0.0.1/private',
          'localPath': '/private',
          'artworkUrl': 42,
          'genres': 'malformed',
        })!;
        expect(song.pageUrl, isNull);
        expect(song.localPath, isNull);
      }
    },
  );

  test('a shared track keeps artwork from a public https host', () {
    expect(
      trackFromShared(_shared('https://i.ytimg.com/vi/abc/hq.jpg'))?.artworkUrl,
      'https://i.ytimg.com/vi/abc/hq.jpg',
    );
  });

  test('a shared track drops artwork that points at this machine or LAN', () {
    for (final url in [
      'http://i.ytimg.com/a.jpg',
      'https://127.0.0.1:8080/a.jpg',
      'https://192.168.1.10/a.jpg',
      'https://localhost/a.jpg',
      'https://printer.local/a.jpg',
      'https://[::1]/a.jpg',
      'https://router/a.jpg',
    ]) {
      expect(trackFromShared(_shared(url))?.artworkUrl, isNull, reason: url);
    }
  });
}
