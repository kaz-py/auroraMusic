import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/import/application/spotify_import_history.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_flow.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/spotify_import_fake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpotifyImportHistory', () {
    Future<SpotifyImportHistory> history([
      Map<String, Object> values = const {},
    ]) async {
      SharedPreferences.setMockInitialValues(values);
      return SpotifyImportHistory(await SharedPreferences.getInstance());
    }

    test('is empty before the first import', () async {
      expect((await history()).read(), isNull);
    });

    test('round-trips the last import', () async {
      final store = await history();
      await store.write(
        SpotifyImportRecord(
          source: 'YourLibrary.json',
          count: 412,
          at: DateTime(2026, 3, 4, 14, 22),
        ),
      );
      final record = store.read()!;
      expect(record.source, 'YourLibrary.json');
      expect(record.count, 412);
      expect(record.at, DateTime(2026, 3, 4, 14, 22));
    });

    test('ignores a corrupted record', () async {
      for (final raw in ['not json', '[]', '{"source":"a"}']) {
        final store = await history({'spotifyImportLastRun': raw});
        expect(store.read(), isNull, reason: raw);
      }
    });
  });

  test('the export result counts liked songs and playlist entries', () {
    const song = SpotifyImportTrack(title: 'A', artist: 'B');
    final result = const SpotifyImportResult(
      playlists: [
        SpotifyImportPlaylist(name: 'One', tracks: [song, song]),
      ],
      skipped: 0,
      likedTracks: [song],
    ).from('export.zip');
    expect(result.trackCount, 3);
    expect(result.sourceName, 'export.zip');
  });

  group('SpotifyImportFlow remembers what was read', () {
    test('from a data file', () async {
      final app = await FakeImportController.create()
        ..picked = const SpotifyImportResult(
          playlists: [],
          skipped: 0,
          sourceName: 'YourLibrary.json',
        )
        ..summary = const SpotifyImportSummary(trackCount: 7);
      final flow = SpotifyImportFlow(app);
      addTearDown(flow.dispose);

      await flow.pickArchive();

      expect(flow.lastImport?.source, 'YourLibrary.json');
      expect(flow.lastImport?.count, 7);
      expect(flow.notice, contains('Emparejando'));
      expect(flow.busy, isFalse);
    });

    test('from a link, with the songs read and not the merged list', () async {
      final app = await FakeImportController.create()
        ..playlists = [
          MusicPlaylist(
            id: 'l',
            name: 'Mix',
            trackIds: ['a', 'b', 'c', 'd', 'e'],
          ),
        ]
        ..summary = const SpotifyImportSummary(
          playlistIds: ['l'],
          trackCount: 2,
        );
      final flow = SpotifyImportFlow(app)..link.text = ' https://x ';
      addTearDown(flow.dispose);

      await flow.importLink();

      expect(app.links, ['https://x']);
      expect(flow.lastImport?.source, 'Mix');
      expect(flow.lastImport?.count, 2);
      expect(flow.link.text, isEmpty);
    });

    test('from a reimport', () async {
      final app = await FakeImportController.create()
        ..reimported = const SpotifyReimportResult(
          added: 0,
          total: 30,
          playlistName: 'Mix',
        );
      final flow = SpotifyImportFlow(app);
      addTearDown(flow.dispose);

      await flow.reimport();

      expect(flow.lastImport?.count, 30);
      expect(flow.notice, contains('No hay canciones nuevas'));
    });

    test('but nothing when the picker is cancelled', () async {
      final app = await FakeImportController.create();
      final flow = SpotifyImportFlow(app);
      addTearDown(flow.dispose);

      await flow.pickArchive();

      expect(flow.lastImport, isNull);
      expect(flow.notice, isNull);
    });
  });
}
