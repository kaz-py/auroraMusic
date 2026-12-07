import 'dart:async';

import 'package:aurora_music/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/controller_harness.dart';

void main() {
  test('clearing search invalidates an in-flight result', () async {
    final source = FakeSource()..pendingSearch = Completer<List<Track>>();
    final controller = await createTestController(source: source);
    addTearDown(() => closeTestController(controller));
    final searching = controller.search('consulta');
    await controller.search('');
    source.pendingSearch!.complete([first]);
    await searching;
    expect(controller.searchResults, isEmpty);
    expect(controller.searching, isFalse);
  });

  test(
    'requested discovery is bounded, deduplicated, and library-neutral',
    () async {
      final source = FakeSource();
      final controller = await createTestController(
        tracks: [first, second, third],
        source: source,
      );
      addTearDown(() => closeTestController(controller));
      source.searchMatches = [
        first,
        const Track(
          id: 'new-one',
          title: 'Nuevo uno',
          artist: 'Artista',
          pageUrl: 'https://youtu.be/new-one',
        ),
        const Track(
          id: 'new-one',
          title: 'Duplicado',
          artist: 'Artista',
          pageUrl: 'https://youtu.be/new-one',
        ),
        const Track(
          id: 'url-copy',
          title: 'Mismo video con otro ID',
          artist: 'Artista',
          pageUrl: 'https://www.youtube.com/watch?v=new-one&feature=share',
        ),
        const Track(id: 'unplayable', title: 'Sin enlace', artist: 'Artista'),
        const Track(
          id: 'pending',
          title: 'Pendiente',
          artist: 'Artista',
          pageUrl: 'https://youtu.be/pending',
          spotifyMatchPending: true,
        ),
        for (var i = 2; i <= 8; i++)
          Track(
            id: 'new-$i',
            title: 'Nuevo $i',
            artist: 'Artista',
            pageUrl: 'https://youtu.be/new-$i',
          ),
      ];

      await controller.discoverRecommendations();

      expect(source.searchQueries, ['Artista songs']);
      expect(source.searchLimits, [12]);
      expect(controller.discoveredRecommendations, hasLength(6));
      expect(
        controller.discoveredRecommendations.map((track) => track.id).toSet(),
        hasLength(6),
      );
      expect(controller.tracks.map((track) => track.id).toSet(), {
        'one',
        'two',
        'three',
      });
      expect(
        (await controller.database.readTracks())
            .map((track) => track.id)
            .toSet(),
        {'one', 'two', 'three'},
      );

      source.searchMatches = [
        for (var i = 9; i <= 14; i++)
          Track(
            id: 'refresh-$i',
            title: 'Refresco $i',
            artist: 'Otra',
            pageUrl: 'https://youtu.be/refresh-$i',
          ),
      ];
      await controller.discoverRecommendations();
      expect(
        controller.discoveredRecommendations.map((track) => track.id).toSet(),
        {
          'refresh-9',
          'refresh-10',
          'refresh-11',
          'refresh-12',
          'refresh-13',
          'refresh-14',
        },
      );
    },
  );

  test('cancelled discovery ignores its late source result', () async {
    final source = FakeSource()..pendingSearch = Completer<List<Track>>();
    final controller = await createTestController(
      tracks: [first, second],
      source: source,
    );
    addTearDown(() => closeTestController(controller));
    final discovery = controller.discoverRecommendations();
    controller.cancelRecommendationDiscovery();
    source.pendingSearch!.complete([third]);
    await discovery;

    expect(controller.discoveredRecommendations, isEmpty);
    expect(controller.discoveringRecommendations, isFalse);
  });

  test('discovery failure stays separate from the main search error', () async {
    final source = FakeSource()..searchError = StateError('offline');
    final controller = await createTestController(
      tracks: [first, second],
      source: source,
    );
    addTearDown(() => closeTestController(controller));

    await controller.discoverRecommendations();

    expect(controller.recommendationDiscoveryError, contains('offline'));
    expect(controller.error, isNull);
    expect(controller.searching, isFalse);
  });

  test(
    'stale discovery results are discarded after favorite taste changes',
    () async {
      final source = FakeSource()..pendingSearch = Completer<List<Track>>();
      final controller = await createTestController(
        tracks: [first, second, third],
        source: source,
      );
      addTearDown(() => closeTestController(controller));
      final discovery = controller.discoverRecommendations();
      await waitFor(() => source.searchQueries.isNotEmpty);
      await controller.toggleFavorite(first);
      source.pendingSearch!.complete([
        third.copyWith(pageUrl: 'https://youtu.be/fresh'),
      ]);
      await discovery;

      expect(controller.discoveredRecommendations, isEmpty);
      expect(controller.discoveringRecommendations, isFalse);
    },
  );
}
