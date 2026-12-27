import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/dj_signals.dart';
import 'package:aurora_music/features/library/application/artist_overview.dart';
import 'package:flutter_test/flutter_test.dart';

Track _track(String id, String artist, [String? album]) =>
    Track(id: id, title: id, artist: artist, album: album);

void main() {
  final own = _track('a', 'Marea Baja', 'Costa');
  final shared = _track('b', 'Marea Baja, Neón Sur', 'Ola');
  final guest = _track('c', 'Neón Sur & Marea Baja');
  final other = _track('d', 'Bruma', 'Delta');

  test('keeps the tracks where the artist is the only or first credit', () {
    expect(artistTracks('marea baja', [own, shared, guest, other]), [
      own,
      shared,
    ]);
    expect(artistTracks('', [own]), isEmpty);
  });

  test('names the other credited artists', () {
    expect(collaborators('Marea Baja', own), isNull);
    expect(collaborators('Marea Baja', shared), 'Neón Sur');
  });

  test('orders by completed plays, favourites, then recency', () {
    final tracks = [
      for (final id in ['1', '2', '3', '4']) _track(id, 'X'),
    ];
    final plays = completedPlays([
      DjEvent(DjSignal.complete, '3', DateTime(2026)),
      DjEvent(DjSignal.skip, '1', DateTime(2026)),
    ]);
    expect(plays, {'3': 1});
    expect(
      byListening(
        tracks,
        plays: plays,
        favoriteIds: {'4'},
        recent: [tracks[1]],
      ).map((t) => t.id),
      ['3', '4', '2', '1'],
    );
  });

  test('groups the named albums, largest first', () {
    final albums = artistAlbums([
      shared,
      own,
      _track('e', 'Marea Baja', 'costa '),
      guest,
    ]);
    expect(albums.map((a) => a.title), ['Costa', 'Ola']);
    expect(albums.first.tracks, hasLength(2));
  });
}
