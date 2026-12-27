import 'package:aurora_music/features/library/presentation/artist_mode.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_host.dart';
import 'package:aurora_music/features/playback/presentation/vinyl_player.dart';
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

  testWidgets(
    'Queue deduplicates playback context and selects the tapped song',
    (tester) async {
      final controller = harness.controller;
      final one = controller.tracks.firstWhere((track) => track.id == 'one');
      final two = controller.tracks.firstWhere((track) => track.id == 'two');
      await tester.runAsync(
        () => controller.playTrack(one, context: [one, two, one]),
      );
      await harness.mount(tester, const Size(320, 800));
      await harness.openFromMoreViews(tester, 'Cola de reproducción');
      final rows = find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(ListTile),
      );
      // The panel shows the current track separately and only «A continuación»
      // in the list: with the deduplicated queue [one, two] one row remains
      // (without dedupe, two).
      expect(controller.queue.map((track) => track.id), ['one', 'two']);
      expect(find.text('1 canciones'), findsOneWidget);
      expect(rows, findsNWidgets(1));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(rows.at(0));
      await tester.pumpAndSettle();
      final opened = <String>[];
      final navigator = controller.artistNavigator;
      controller.artistNavigator = (artist) async => opened.add(artist);
      final credit = find.descendant(
        of: rows,
        matching: find.textContaining(two.artist),
      );
      await tester.tapAt(tester.getTopLeft(credit) + const Offset(5, 8));
      await tester.pumpAndSettle();
      expect(opened, [two.artist]);
      expect(controller.queueIndex, 0);
      controller.artistNavigator = navigator;
      await tester.runAsync(() async {
        await tester.tap(
          find.descendant(of: rows, matching: find.text(two.title)),
        );
        for (var attempt = 0; attempt < 200 && controller.busy; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(controller.busy, isFalse);
      await tester.pumpAndSettle();
      expect(controller.queueIndex, 1);
      expect(controller.queue.map((track) => track.id), ['one', 'two']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Full player, queue and real EQ bands fit a narrow screen', (
    tester,
  ) async {
    final controller = harness.controller;
    await tester.runAsync(
      () => controller.playTrack(
        controller.tracks.first,
        context: controller.tracks,
      ),
    );
    await harness.mount(tester, const Size(320, 800), scale: 2, animated: true);
    expect(harness.audio.analysisEnabled, isFalse);
    // Tapping the mini opens the player (section 4, Vinyl).
    await tester.tap(
      find.descendant(
        of: find.byType(MiniPlayerGestures),
        matching: find.byType(Artwork),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(VinylPlayer), findsOneWidget);
    expect(find.byType(MiniPlayerGestures), findsNothing);
    expect(harness.audio.analysisEnabled, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(harness.audio.analysisEnabled, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(harness.audio.analysisEnabled, isTrue);
    controller.setReducedMotion(true);
    await tester.pump(const Duration(milliseconds: 500));
    expect(harness.audio.analysisEnabled, isFalse);
    controller.setReducedMotion(false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(harness.audio.analysisEnabled, isTrue);
    expect(tester.takeException(), isNull);
    // Lyrics: artist mode (section 6) and exit with «Salir del modo letra».
    // The mobile player scrolls at 200 % text: its actions (EQ, lyrics, queue)
    // end up below the fold.
    await tester.ensureVisible(find.text('Letra'));
    await tester.pump();
    await tester.tap(find.text('Letra'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(harness.audio.analysisEnabled, isFalse);
    expect(find.byType(ArtistModePage), findsOneWidget);
    final closeLyrics = find.byTooltip('Salir del modo letra');
    expect(closeLyrics, findsOneWidget);
    await tester.tap(closeLyrics);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    // Equalizer: its real bands fit 320 dp at 200 % text.
    await tester.ensureVisible(find.text('EQ'));
    await tester.pump();
    await tester.tap(find.text('EQ'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(harness.audio.analysisEnabled, isTrue);
    expect(find.text('60'), findsOneWidget);
    expect(find.text('12k'), findsOneWidget);
    expect(find.text('Almacenamiento y biblioteca'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Cerrar ecualizador'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(harness.audio.analysisEnabled, isFalse);
    await harness.openFromMoreViews(tester, 'Cola de reproducción');
    expect(find.text('A continuación'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
