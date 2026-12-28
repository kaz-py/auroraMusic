import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/features/library/data/follow_repository.dart';
import 'package:aurora_music/features/library/domain/follow_models.dart';
import 'package:aurora_music/features/library/presentation/playlist_download_button.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

class _PlaylistSource extends FakeSource {
  @override
  Future<List<Track>> importPlaylist(Uri url) async => const [
    Track(id: 'a', title: 'Primera', artist: 'Marea', album: 'Costa'),
    Track(id: 'c', title: 'Tercera', artist: 'Sur', album: 'Isla'),
  ];
}

void main() {
  late AppController controller;
  late FollowService follows;

  Future<void> mount(WidgetTester tester) async {
    await tester.runAsync(() async {
      controller = await createTestController(
        source: _PlaylistSource(),
        tracks: const [
          Track(id: 'a', title: 'Primera', artist: 'Marea', album: 'Costa'),
          Track(id: 'b', title: 'Segunda', artist: 'Marea', album: 'Costa'),
        ],
        playlists: const [
          MusicPlaylist(
            id: 'spotify_list_1_0',
            name: 'Rock',
            trackIds: ['a', 'b'],
          ),
        ],
      );
      await controller.toggleFavorite(controller.tracks.last);
      await controller.importPlaylist('https://example.org/playlist');
      follows = FollowService(
        repository: FollowRepository(controller.database),
        fetchArtist: (_) async => const ArtistPage(),
        findArtist: (_) async => const [],
      );
      await follows.repository.follow('UC1', 'Marea');
      await follows.repository.addNews([
        NewRelease(
          id: 'new',
          artistId: 'UC1',
          artistName: 'Marea',
          title: 'Sencillo nuevo',
          subtitle: 'Sencillo',
          detectedAt: DateTime.now(),
        ),
      ]);
      await follows.load();
    });
    addTearDown(() async {
      follows.dispose();
      await tester.runAsync(() => closeTestController(controller));
    });
    await tester.binding.setSurfaceSize(const Size(1300, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModernLibraryPage(
            data: LibraryPageData(
              controller: controller,
              followService: follows,
              playlist: null,
              likesSelected: false,
              onClearSelection: () {},
              onSelectLikes: () {},
              onSelectPlaylist: (_) {},
              onImportSpotify: () {},
              onCreatePlaylist: () {},
              onOpenEntry: (_) {},
              askText: (_, _, {initial = ''}) async => null,
              confirm: (_, _, {confirmLabel = ''}) async => false,
              onSelectMatch: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  test('link imports preserve saved tracks and allow explicit saves', () async {
    final c = await createTestController(
      source: _PlaylistSource(),
      tracks: const [Track(id: 'a', title: 'Saved', artist: 'Marea')],
    );
    addTearDown(() => closeTestController(c));
    await c.importPlaylist('https://example.org/playlist');
    await c.importPlaylist('https://example.org/playlist');
    final saved = await c.database.readTracks();
    expect(saved.singleWhere((t) => t.inLibrary).title, 'Saved');
    final imported = saved.singleWhere((t) => !t.inLibrary);
    expect(imported.id, 'c');
    await c.toggleFavorite(imported);
    expect((await c.database.readTracks()).every((t) => t.inLibrary), isTrue);
  });

  testWidgets('shows origin, albums and the last liked song', (tester) async {
    await mount(tester);

    expect(find.text('Importada de Spotify'), findsOneWidget);
    expect(find.text('Álbum de Marea'), findsOneWidget);
    expect(find.text('Isla'), findsNothing);
    expect(
      find.text('Última: ${controller.tracks.last.title}'),
      findsOneWidget,
    );

    await tester.tap(find.text('Álbumes'));
    await tester.pump();
    expect(find.text('Rock'), findsNothing);
    expect(find.text('Isla'), findsOneWidget);

    await tester.tap(find.text('Costa'));
    await tester.pumpAndSettle();
    expect(find.text('Primera'), findsOneWidget);
    expect(find.text('Segunda'), findsOneWidget);
  });

  testWidgets('playlist progress and cancellation are scoped to the list', (
    tester,
  ) async {
    await mount(tester);
    final active = DownloadJob(
      id: 'active',
      track: controller.tracks.first,
      playlistId: 'one',
      status: DownloadStatus.downloading,
      progress: .5,
    );
    final other = DownloadJob(
      id: 'other',
      track: controller.tracks.last,
      playlistId: 'two',
    );
    controller.downloads = [active, other];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => PlaylistDownloadButton(
              controller: controller,
              playlistId: 'one',
              tracks: [active.track],
              modern: true,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Cancelar · 0/1 (50%)'));
    await tester.pumpAndSettle();
    expect(active.status, DownloadStatus.cancelled);
    expect(other.status, DownloadStatus.queued);
    expect(find.text('Reintentar lista'), findsOneWidget);
  });

  testWidgets('news of followed artists can be marked as seen', (tester) async {
    await mount(tester);
    await tester.ensureVisible(find.text('Marcar como vistas'));
    await tester.pump();
    expect(find.text('Sencillo nuevo'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Marcar como vistas'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(find.text('Novedades de tus artistas'), findsNothing);
  });
}
