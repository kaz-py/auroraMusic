import 'package:aurora_music/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ui_harness.dart';

void main() {
  setUpAll(loadUiFonts);

  late UiHarness harness;

  setUp(() async {
    harness = await UiHarness.create();
  });

  tearDown(() async {
    await harness.dispose();
  });

  testWidgets('Inicio shows honest cold-start recommendations that play', (
    tester,
  ) async {
    await harness.mount(tester, const Size(800, 900));

    final handle = tester.ensureSemantics();
    // Cold-start honesty lives in the personal DJ section.
    await harness.reveal(
      tester,
      find.text('Aún no hay señales personales; elegimos de tu biblioteca'),
    );
    expect(find.text('Tu DJ personal'), findsOneWidget);
    expect(find.textContaining('De tu biblioteca'), findsWidgets);
    final recommended = harness.controller.recommendations.first.track;
    await tester.tap(
      find.bySemanticsLabel('Reproducir ${recommended.title}').first,
    );
    await tester.pumpAndSettle();

    expect(harness.controller.currentTrack?.id, recommended.id);
    expect(tester.takeException(), isNull);
    handle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('liked-only library can still discover by its strongest artist', (
    tester,
  ) async {
    final controller = harness.controller;
    await controller.toggleFavorite(controller.tracks[0]);
    await controller.toggleFavorite(controller.tracks[1]);
    harness.source.searchMatches = const [
      Track(
        id: 'liked-discovery',
        title: 'New pick',
        artist: 'Aurora',
        pageUrl: 'https://youtu.be/liked-discovery',
      ),
    ];
    await harness.mount(tester, const Size(800, 900));

    expect(controller.recommendations, isEmpty);
    expect(controller.canDiscoverRecommendations, isTrue);
    await tester.tap(find.byTooltip('DJ').first);
    await tester.pumpAndSettle();
    await harness.reveal(tester, find.text('Buscar novedades'));
    await tester.tap(find.text('Buscar novedades'));
    await tester.pumpAndSettle();

    expect(harness.source.searchQueries, ['Aurora songs']);
    await tester.tap(find.byTooltip('Inicio').first);
    await tester.pumpAndSettle();
    await harness.reveal(tester, find.text('New pick'));
    expect(find.text('New pick'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'DJ controls start and stop recommendation without pausing audio',
    (tester) async {
      final controller = harness.controller;
      await controller.playTrack(controller.tracks.first);
      final currentId = controller.currentTrack?.id;
      final audioLoads = harness.audio.loadCount;
      await harness.mount(tester, const Size(800, 900));
      await tester.tap(find.byTooltip('DJ').first);
      await tester.pumpAndSettle();
      await harness.reveal(tester, find.text('Iniciar DJ'));
      await tester.tap(find.text('Iniciar DJ'));
      await tester.pumpAndSettle();

      expect(controller.personalDjActive, isTrue);
      expect(controller.audio.isPlaying, isTrue);
      expect(controller.currentTrack?.id, currentId);
      expect(harness.audio.loadCount, audioLoads);
      await tester.tap(find.text('Detener DJ'));
      await tester.pumpAndSettle();

      expect(controller.personalDjActive, isFalse);
      expect(controller.audio.isPlaying, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'YouTube discovery runs only on request and stays outside library',
    (tester) async {
      final controller = harness.controller;
      await harness.mount(tester, const Size(800, 900));
      harness.source.searchMatches = const [
        Track(
          id: 'discovered',
          title: 'Una sugerencia nueva',
          artist: 'Aurora',
          pageUrl: 'https://youtu.be/discovered',
        ),
      ];
      expect(harness.source.searchQueries, isEmpty);
      await tester.tap(find.byTooltip('DJ').first);
      await tester.pumpAndSettle();
      await harness.reveal(tester, find.text('Buscar novedades'));
      await tester.tap(find.text('Buscar novedades'));
      await tester.pumpAndSettle();

      expect(harness.source.searchQueries, ['Aurora songs']);
      await tester.tap(find.byTooltip('Inicio').first);
      await tester.pumpAndSettle();
      await harness.reveal(tester, find.text('Encontradas en YouTube'));
      expect(find.text('Una sugerencia nueva'), findsOneWidget);
      expect(find.text('Encontradas en YouTube'), findsOneWidget);
      expect(controller.tracks.map((track) => track.id).toSet(), {
        'one',
        'two',
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
