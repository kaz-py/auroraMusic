import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/account/data/library_snapshot_store.dart';
import 'package:aurora_music/features/account/data/sync_store.dart';
import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:aurora_music/features/library/domain/library_collections.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

Track _track(String id, {String? album, String? localPath}) => Track(
  id: id,
  title: id,
  artist: 'Marea Baja',
  album: album,
  localPath: localPath,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('albums group the saved tracks only', () {
    final albums = libraryAlbums(
      tracks: [
        _track('liked', album: 'Costa'),
        _track('listed', album: 'costa '),
        _track('local', album: 'Ruta', localPath: '/m/local.opus'),
        _track('played', album: 'Otro'),
        _track('noAlbum'),
      ],
      favoriteIds: {'liked', 'noAlbum'},
      playlists: const [
        MusicPlaylist(id: 'list_1', name: 'L', trackIds: ['listed']),
      ],
    );

    expect([for (final a in albums) a.title], ['Costa', 'Ruta']);
    expect(albums.first.tracks, hasLength(2));
  });

  test('origin falls back to the Spotify id of older playlists', () {
    expect(
      playlistOriginOf(const MusicPlaylist(id: 'spotify_list_1_0', name: 'a')),
      PlaylistOrigin.spotify,
    );
    expect(
      playlistOriginOf(const MusicPlaylist(id: 'list_1', name: 'a')),
      isNull,
    );
  });

  test('latest favorite is the last one added that still exists', () {
    expect(
      latestFavorite({'a', 'b', 'gone'}, [_track('b'), _track('a')])?.id,
      'b',
    );
    expect(latestFavorite({}, [_track('a')]), isNull);
  });

  test('description and origin survive edits and a reload', () async {
    final controller = await createTestController(
      tracks: [_track('one')],
      playlists: const [
        MusicPlaylist(id: 'list_1', name: 'Viaje', origin: PlaylistOrigin.link),
      ],
    );
    addTearDown(() => closeTestController(controller));

    await controller.setPlaylistDescription(
      controller.playlists.single,
      '  Rutas largas  ',
    );
    await controller.renamePlaylist(controller.playlists.single, 'Viaje 2');
    await controller.addToPlaylist(controller.playlists.single, _track('one'));

    final stored = (await controller.database.readPlaylists()).single;
    expect(stored.description, 'Rutas largas');
    expect(stored.origin, PlaylistOrigin.link);
  });

  group('snapshot sync', () {
    Future<(LibraryDatabase, LibrarySnapshotStore)> device() async {
      SharedPreferences.setMockInitialValues({});
      final database = LibraryDatabase.memory();
      addTearDown(database.close);
      final store = LibrarySnapshotStore(
        database: database,
        preferences: await SharedPreferences.getInstance(),
        deviceId: 'device',
      );
      return (database, store);
    }

    test('a playlist without details keeps its old payload', () async {
      final (database, store) = await device();
      await database.savePlaylist(
        const MusicPlaylist(id: 'list_1', name: 'Viaje'),
      );

      final item = (await store.read('user')).items['playlists:list_1']!;

      expect(item.payload.keys, unorderedEquals(['name', 'tracks']));
    });

    test('details travel in the payload and are applied', () async {
      final (database, store) = await device();
      await database.savePlaylist(
        const MusicPlaylist(
          id: 'list_1',
          name: 'Viaje',
          description: 'Rutas',
          origin: PlaylistOrigin.friend,
        ),
      );
      final payload = (await store.read(
        'user',
      )).items['playlists:list_1']!.payload;
      expect(payload['description'], 'Rutas');
      expect(payload['origin'], 'friend');

      final (other, _) = await device();
      await other.applyRemoteRow('playlists', {
        ...payload,
        'id': 'list_1',
        'deleted': false,
      });
      final applied = (await other.readPlaylists()).single;
      expect(applied.description, 'Rutas');
      expect(applied.origin, PlaylistOrigin.friend);
    });

    test('a row from an older version keeps the local details and an empty '
        'description removes them', () async {
      final (database, _) = await device();
      await database.savePlaylist(
        const MusicPlaylist(id: 'list_1', name: 'A', description: 'Local'),
      );
      final row = <String, dynamic>{
        'id': 'list_1',
        'name': 'B',
        'tracks': <Object>[],
        'deleted': false,
      };

      await database.applyRemoteRow('playlists', row);
      var saved = (await database.readPlaylists()).single;
      expect((saved.name, saved.description), ('B', 'Local'));

      await database.applyRemoteRow('playlists', {...row, 'description': ''});
      saved = (await database.readPlaylists()).single;
      expect(saved.description, '');
    });
  });
}
