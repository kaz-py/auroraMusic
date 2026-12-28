import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/presentation/dj_discovery_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Track song(String artist, int i) => Track(
  id: 't$i',
  title: 'Song $i',
  artist: artist,
  pageUrl: 'https://youtu.be/t$i',
);

void main() {
  testWidgets('cold start asks for 3-5 artists at 360x740 x1.3', (
    tester,
  ) async {
    late AppController app;
    await tester.runAsync(() async {
      app = await createTestController(
        tracks: [
          for (final artist in ['Ana', 'Beto', 'Carla', 'Dani', 'Eva'])
            for (var i = 0; i < 2; i++) song(artist, artist.hashCode + i),
        ],
      );
    });
    addTearDown(() => tester.runAsync(() => closeTestController(app)));
    expect(app.djNeedsColdStart, isTrue);

    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 740),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: DjDiscoveryPage(controller: app, onSearch: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('Elige 3 a 5 artistas que te gusten'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('dj-cold-start')), findsOneWidget);

    final search = find.byKey(const ValueKey('dj-cold-start-search'));
    await tester.enterText(search, 'ana');
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Beto'), findsNothing);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    for (final artist in ['Ana', 'Beto', 'Carla']) {
      final chip = find.text(artist);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }
    expect(find.text('3 de 3 a 5'), findsOneWidget);
    final apply = find.byKey(const ValueKey('dj-cold-start-apply'));
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
    await tester.tap(apply);
    await tester.pumpAndSettle();

    expect(app.djSeedArtists.length, inInclusiveRange(3, 5));
    expect(app.djNeedsColdStart, isFalse);
    expect(find.byKey(const ValueKey('dj-cold-start')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
