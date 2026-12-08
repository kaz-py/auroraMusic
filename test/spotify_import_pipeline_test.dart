import 'dart:async';
import 'dart:math' as math;

import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/import/application/spotify_import_service.dart';
import 'package:aurora_music/features/import/application/spotify_import_store.dart';
import 'package:aurora_music/features/library/data/follow_repository.dart';
import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

class _CountingSource extends FakeSource {
  int active = 0;
  int maxActive = 0;

  @override
  Future<SearchPage> searchPage(
    String query,
    SearchKind kind, {
    String? continuation,
  }) async {
    active++;
    maxActive = math.max(maxActive, active);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return const SearchPage();
    } finally {
      active--;
    }
  }
}

class _GatedSource extends FakeSource {
  final firstSearch = Completer<void>();
  final release = Completer<void>();

  @override
  Future<SearchPage> searchPage(
    String query,
    SearchKind kind, {
    String? continuation,
  }) async {
    if (!firstSearch.isCompleted) firstSearch.complete();
    await release.future;
    return const SearchPage();
  }
}

Track _pending(String id) => Track(
  id: id,
  title: 'Song $id',
  artist: 'Artist $id',
  spotifyUri: 'spotify:track:$id',
  spotifyMatchPending: true,
);

void main() {
  group('SpotifyImportService', () {
    late LibraryDatabase database;
    late AppState state;
    late SpotifyImportService service;

    setUp(() {
      database = LibraryDatabase.memory();
      state = AppState();
      service = SpotifyImportService(
        database: database,
        state: state,
        notify: () {},
      );
    });

    test('liked songs become favourites and artists are followed', () async {
      final summary = await service.importData(
        const SpotifyImportResult(
          playlists: [],
          skipped: 1,
          likedTracks: [
            SpotifyImportTrack(
              title: 'Liked',
              artist: 'First Artist',
              uri: 'spotify:track:liked1',
            ),
          ],
          albums: [SpotifyImportAlbum(name: 'Record', artist: 'Album Artist')],
          artists: [SpotifyImportArtist(name: 'Followed Artist')],
        ),
      );

      expect(summary.likedTracks, 1);
      expect(state.favoriteIds, hasLength(1));
      final saved = await database.readTracks();
      expect(saved.single.title, 'Liked');
      expect(saved.single.isPendingSpotifyMatch, isTrue);
      expect(await database.readFavorites(), state.favoriteIds);
      final followed = await FollowRepository(database).list();
      expect(
        followed.map((artist) => artist.name),
        containsAll(['Album Artist', 'Followed Artist']),
      );
      expect(state.followedArtistKeys(), contains('Followed Artist'));
    });

    test(
      'playlists keep order and reuse tracks already in the library',
      () async {
        await service.importData(
          const SpotifyImportResult(
            playlists: [],
            skipped: 0,
            likedTracks: [
              SpotifyImportTrack(
                title: 'Liked',
                artist: 'Artist',
                uri: 'spotify:track:same',
              ),
            ],
          ),
        );
        final likedId = state.favoriteIds.single;

        await service.importData(
          const SpotifyImportResult(
            skipped: 0,
            playlists: [
              SpotifyImportPlaylist(
                name: 'Road',
                tracks: [
                  SpotifyImportTrack(
                    title: 'Liked',
                    artist: 'Artist',
                    uri: 'spotify:track:same',
                  ),
                  SpotifyImportTrack(
                    title: 'New',
                    artist: 'Artist',
                    uri: 'spotify:track:new',
                  ),
                ],
              ),
            ],
          ),
        );

        expect(state.playlists.single.trackIds, hasLength(2));
        expect(state.playlists.single.trackIds.first, likedId);
        expect(state.tracks, hasLength(2));
      },
    );

    test('reimport adds only songs that are new to the target', () async {
      final existing = Track(
        id: 'existing',
        title: 'Known',
        artist: 'Artist',
        spotifyUri: 'spotify:track:known',
      );
      const target = MusicPlaylist(
        id: 'list',
        name: 'Target',
        trackIds: ['existing'],
      );
      state.tracks = [existing];
      state.playlists = [target];
      await database.saveTrack(existing);
      await database.savePlaylist(target);

      const fetched = [
        SpotifyImportTrack(
          title: 'Known',
          artist: 'Artist',
          uri: 'spotify:track:known',
        ),
        SpotifyImportTrack(
          title: 'Fresh',
          artist: 'Artist',
          uri: 'spotify:track:fresh',
        ),
        SpotifyImportTrack(title: 'Local only', artist: 'Artist'),
        // Repeated row inside the same link must not duplicate.
        SpotifyImportTrack(title: 'Local only', artist: 'Artist'),
      ];

      final first = await service.reimport(target: target, fetched: fetched);
      expect(first.added, 2);
      expect(first.total, 4);
      expect(state.playlists.single.trackIds, hasLength(3));
      final persisted = (await database.readPlaylists()).single;
      expect(persisted.trackIds, hasLength(3));

      final second = await service.reimport(
        target: state.playlists.single,
        fetched: fetched,
      );
      expect(second.added, 0);
      expect(state.playlists.single.trackIds, hasLength(3));
    });
  });

  group('Spotify matching pipeline', () {
    test('never runs more than two YouTube searches at once', () async {
      final source = _CountingSource();
      final tracks = [for (var i = 0; i < 6; i++) _pending('s$i')];
      final controller = await createTestController(
        tracks: tracks,
        source: source,
      );
      addTearDown(() => closeTestController(controller));

      await controller.autoMatchSpotify();

      expect(source.maxActive, lessThanOrEqualTo(2));
      expect(source.maxActive, greaterThan(0));
      expect(controller.spotifyMatchDone, 6);
      expect(controller.spotifyMatching, isFalse);
    });

    test('cancel stops the run and keeps the queue for resuming', () async {
      final source = _GatedSource();
      final tracks = [for (var i = 0; i < 5; i++) _pending('r$i')];
      final controller = await createTestController(
        tracks: tracks,
        source: source,
      );
      addTearDown(() => closeTestController(controller));

      final run = controller.autoMatchSpotify();
      await source.firstSearch.future;
      controller.cancelSpotifyMatch();
      source.release.complete();
      await run;

      expect(controller.spotifyMatching, isFalse);
      final store = SpotifyImportStore(controller.preferences);
      final pending = store.readPendingQueue();
      expect(pending, isNotEmpty);
      expect(
        pending,
        everyElement(isIn([for (final track in tracks) track.id])),
      );

      // A second run picks the saved queue up and finishes it.
      await controller.autoMatchSpotify();
      expect(store.readPendingQueue(), isEmpty);
      expect(controller.spotifyMatchDone, pending.length);
    });
  });
}
