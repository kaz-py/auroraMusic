import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_flow.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/spotify_import_modern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/spotify_import_fake.dart';

const _linkField = ValueKey('spotify-import-link-field');
const _pending = Track(
  id: 'p1',
  title: 'Ola fría',
  artist: 'Neón Sur',
  spotifyMatchPending: true,
);

void main() {
  late FakeImportController app;
  var libraryOpened = 0;

  setUp(() async {
    app = await FakeImportController.create();
    libraryOpened = 0;
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final flow = SpotifyImportFlow(app);
    addTearDown(flow.dispose);
    await flow.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => const ModernSpotifyImportTheme().buildPage(
              context,
              SpotifyImportPageData(
                controller: app,
                flow: flow,
                buildDefault: (_) => const SizedBox(),
                onOpenLibrary: () => libraryOpened++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('pending matches are independent of doubtful count', (
    tester,
  ) async {
    app.tracks = [
      _pending,
      const Track(
        id: 'p2',
        title: 'Otro',
        artist: 'Sur',
        spotifyMatchPending: true,
      ),
    ];
    await pump(tester);
    expect(find.text('Revisar pendientes (2)'), findsOneWidget);
    expect(find.textContaining('Revisar dudosas'), findsNothing);
    app.tracks = [];
    await pump(tester);
    expect(find.textContaining('Revisar pendientes'), findsNothing);
  });

  testWidgets('shows the file steps and an empty result at first', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('Importar de Spotify'), findsOneWidget);
    expect(find.text('Sin cuenta de Spotify'), findsOneWidget);
    expect(find.text('Tu paquete de datos'), findsOneWidget);
    expect(find.textContaining('Todavía no importaste'), findsOneWidget);
    expect(find.text('Completado'), findsNothing);
    expect(find.text('Ver importadas'), findsNothing);
    await tester.tap(find.text('Elegir archivo'));
    await tester.pump();
    expect(app.picks, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('imports a public list from the button inside the field', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Lista pública'));
    await tester.pump();

    await tester.enterText(find.byKey(_linkField), 'https://example');
    await tester.tap(
      find.descendant(
        of: find.byKey(_linkField),
        matching: find.text('Importar'),
      ),
    );
    await tester.pump();

    expect(app.links, ['https://example']);
    expect(find.textContaining('No pedimos usuario'), findsOneWidget);
    expect(find.text('Reimportar'), findsNothing);
  });

  testWidgets('offers to reimport the remembered list', (tester) async {
    app.linkInfo = const SpotifyImportLinkInfo(
      playlistId: 'l',
      link: 'https://example',
      name: 'Mix',
    );
    await pump(tester);
    await tester.tap(find.text('Lista pública'));
    await tester.pump();

    expect(find.byKey(const ValueKey('spotify-reimport')), findsOneWidget);
    expect(find.textContaining('Última lista: Mix'), findsOneWidget);
  });

  testWidgets('breaks the result down and acts on the pending songs', (
    tester,
  ) async {
    app
      ..tracks = [_pending]
      ..spotifyMatchTotal = 4
      ..spotifyMatchDone = 4
      ..spotifyImportFound = 2
      ..spotifyImportDoubtful = 1
      ..spotifyImportMissing = 1;
    await pump(tester);

    expect(find.text('Completado'), findsOneWidget);
    expect(find.text('Encontradas en YouTube'), findsOneWidget);
    expect(find.text('Revisar dudosas (1)'), findsOneWidget);
    expect(find.text('Ola fría'), findsOneWidget);
    expect(find.text('Elegir'), findsOneWidget);

    await tester.tap(find.text('Reintentar las 1'));
    await tester.tap(find.text('Ver importadas'));
    expect(app.retries, 1);
    expect(libraryOpened, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a running match can be cancelled', (tester) async {
    app
      ..spotifyMatching = true
      ..spotifyMatchTotal = 4
      ..spotifyMatchDone = 1;
    await pump(tester);

    expect(find.text('Emparejando'), findsOneWidget);
    expect(find.text('Emparejando 1 de 4 canciones…'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    expect(app.cancels, 1);
    // Importing again waits until the matching pass ends.
    await tester.tap(find.text('Elegir archivo'));
    expect(app.picks, 0);
  });

  testWidgets('a stopped match says how far it got', (tester) async {
    app
      ..spotifyMatchTotal = 4
      ..spotifyMatchDone = 1;
    await pump(tester);

    expect(find.text('Detenido'), findsOneWidget);
    expect(find.text('Último emparejamiento: 1 de 4.'), findsOneWidget);
  });

  testWidgets('the result panel can be hidden and shown again', (tester) async {
    await pump(tester);

    await tester.tap(find.byTooltip('Ocultar panel'));
    await tester.pump();
    expect(find.text('Resultado'), findsNothing);

    await tester.tap(find.text('Mostrar resultado'));
    await tester.pump();
    expect(find.text('Resultado'), findsOneWidget);
  });

  testWidgets('keeps the chosen method when the window gets narrow', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Lista pública'));
    await tester.pump();

    tester.view.physicalSize = const Size(600, 900);
    await tester.pump();

    expect(find.byKey(_linkField), findsOneWidget);
  });

  for (final (name, size, scale) in [
    ('phone', const Size(360, 740), 1.3),
    ('narrow phone', const Size(320, 640), 2.0),
    ('smallest wide layout', const Size(980, 700), 1.3),
    ('desktop with large text', const Size(1440, 900), 2.0),
  ]) {
    testWidgets('does not overflow on a $name', (tester) async {
      app
        ..tracks = [_pending]
        ..error = 'No se pudo leer el archivo.'
        ..spotifyMatchTotal = 412
        ..spotifyMatchDone = 412
        ..spotifyImportFound = 361
        ..spotifyImportDoubtful = 38
        ..spotifyImportMissing = 13
        ..linkInfo = const SpotifyImportLinkInfo(
          playlistId: 'l',
          link: 'https://example',
          name: 'Una lista con un nombre bastante largo',
        );
      await app.preferences.setString(
        'spotifyImportLastRun',
        '{"source":"my_spotify_data_with_a_long_name.zip","count":412,'
            '"at":"2026-01-02T03:04:00"}',
      );
      await pump(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Lista pública'));
      await tester.tap(find.text('Lista pública'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
