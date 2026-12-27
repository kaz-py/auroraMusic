import 'dart:async';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/dj/application/home_recommendations.dart';
import 'package:aurora_music/features/dj/application/reco_memory.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';
import 'package:aurora_music/features/home/presentation/themes/modern/modern_home_feed.dart';
import 'package:aurora_music/features/home/presentation/themes/modern/modern_home_page.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/features/library/data/follow_repository.dart';
import 'package:aurora_music/features/library/domain/follow_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Track _song(String video, String title, String artist) => Track(
  id: 'yt:$video',
  title: title,
  artist: artist,
  pageUrl: 'https://www.youtube.com/watch?v=$video',
);

void main() {
  final liked = _song('liked000001', 'Querida', 'Marea');
  final fresh = _song('fresh000001', 'Hallazgo', 'Bruma');
  late AppController controller;
  late FollowService follows;
  late HomeRecommendations suggestions;
  late List<SearchEntry> opened;
  late Completer<List<Track>> radio;
  late Future<ArtistPage> Function(String id) artistPage;

  Future<HomePageData> create(
    WidgetTester tester, {
    bool followed = false,
    bool news = false,
    bool load = true,
  }) async {
    opened = [];
    radio = Completer<List<Track>>();
    artistPage = (_) async => const ArtistPage();
    await tester.runAsync(() async {
      controller = await createTestController(tracks: [liked]);
      await controller.toggleFavorite(controller.tracks.first);
      // The shared anti-repetition memory would outlive each test's zone.
      controller.suggestionsApi = SuggestionsApi(
        memory: RecsMemory(persist: false),
      );
      follows = FollowService(
        repository: FollowRepository(controller.database),
        fetchArtist: (id) => artistPage(id),
        findArtist: (_) async => const [],
      );
      if (followed) await follows.repository.follow('UC1', 'Marea');
      if (news) {
        await follows.repository.addNews([
          NewRelease(
            id: 'MPREb_new',
            artistId: 'UC1',
            artistName: 'Marea',
            title: 'Disco nuevo',
            subtitle: 'Álbum • Marea • 2026',
            detectedAt: DateTime.now(),
          ),
        ]);
      }
      if (load) await follows.load();
    });
    suggestions = HomeRecommendations(controller, related: (_) => radio.future);
    addTearDown(() async {
      suggestions.dispose();
      follows.dispose();
      await tester.runAsync(() => closeTestController(controller));
    });
    return HomePageData(
      controller: controller,
      onSearch: () {},
      onDownloads: () {},
      onLikes: () {},
      onOpenPlaylist: (_) {},
      recommendations: const [],
      recommendedTracks: const [],
      personalized: true,
      followed: const [],
      suggestions: suggestions,
      follow: follows,
      onOpenEntry: opened.add,
    );
  }

  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1300, 900),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Widget recommendations(HomePageData data) => SingleChildScrollView(
    child: ModernHomeRecommendations(data: data, suggestions: suggestions),
  );

  Widget releases(HomePageData data) => SingleChildScrollView(
    child: ModernHomeReleases(data: data, follow: follows),
  );

  group('Recomendaciones', () {
    testWidgets('shows loading, then cards that play', (tester) async {
      final data = await create(tester);
      await mount(tester, recommendations(data));
      expect(find.text('Buscando recomendaciones…'), findsOneWidget);

      radio.complete([fresh]);
      await settle(tester);
      expect(find.text('Buscando recomendaciones…'), findsNothing);
      expect(find.text('Hallazgo'), findsOneWidget);
      expect(find.text('Bruma'), findsOneWidget);

      await tester.tap(find.text('Hallazgo'));
      await settle(tester);
      expect(controller.nowTrack?.id, fresh.id);
      await tester.pumpWidget(const SizedBox.shrink());
      await settleLyricsIo(tester);
    });

    testWidgets('explains an empty result', (tester) async {
      final data = await create(tester);
      await mount(tester, recommendations(data));
      radio.complete(const []);
      await settle(tester);

      expect(find.textContaining('Marca canciones'), findsOneWidget);
    });

    testWidgets('reports a failure and retries', (tester) async {
      final data = await create(tester);
      await mount(tester, recommendations(data));
      radio.completeError(StateError('offline'));
      await settle(tester);
      expect(find.textContaining('No se pudo consultar'), findsOneWidget);

      radio = Completer<List<Track>>()..complete([fresh]);
      await tester.tap(find.text('Reintentar'));
      await settle(tester);
      expect(find.text('Hallazgo'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
    });
  });

  group('Últimos lanzamientos', () {
    testWidgets('lists releases and opens the album', (tester) async {
      final data = await create(tester, followed: true, news: true);
      await mount(tester, releases(data));

      expect(find.text('Disco nuevo'), findsOneWidget);
      expect(find.text('Marea'), findsOneWidget);
      await tester.tap(find.text('Disco nuevo'));
      expect(opened.single.browseId, 'MPREb_new');
      expect(opened.single.kind, SearchKind.albums);
    });

    testWidgets('asks to follow artists when there are none', (tester) async {
      final data = await create(tester);
      await mount(tester, releases(data));

      expect(find.textContaining('Aún no sigues'), findsOneWidget);
    });

    testWidgets('says when followed artists have nothing new', (tester) async {
      final data = await create(tester, followed: true);
      await mount(tester, releases(data));

      expect(find.textContaining('Sin lanzamientos nuevos'), findsOneWidget);
    });

    testWidgets('shows loading until the follows are read', (tester) async {
      final data = await create(tester, load: false);
      await mount(tester, releases(data));

      expect(find.text('Cargando novedades…'), findsOneWidget);
    });

    testWidgets('reports a failed check', (tester) async {
      final data = await create(tester, followed: true);
      artistPage = (_) async => throw StateError('offline');
      await tester.runAsync(follows.refreshIfDue);
      await mount(tester, releases(data));

      expect(find.textContaining('No se pudieron buscar'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });
  });

  testWidgets('Home places both sections below «Tus listas»', (tester) async {
    final data = await create(tester, followed: true, news: true);
    radio.complete([fresh]);
    await mount(
      tester,
      ModernHomePage(data: data),
      size: const Size(1300, 2000),
    );
    await settle(tester);

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Recomendaciones'), greaterThan(top('Tus listas')));
    expect(top('Últimos lanzamientos'), greaterThan(top('Recomendaciones')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone shows both sections without overflow', (tester) async {
    final data = await create(tester, followed: true, news: true);
    radio.complete([fresh]);
    await mount(
      tester,
      ModernHomePage(data: data),
      size: const Size(360, 3000),
    );
    await settle(tester);

    expect(find.text('Recomendaciones'), findsOneWidget);
    expect(find.text('Hallazgo'), findsOneWidget);
    expect(find.text('Últimos lanzamientos'), findsOneWidget);
    expect(find.byTooltip('Actualizar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
