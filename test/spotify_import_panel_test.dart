import 'package:aurora_music/features/import/presentation/spotify_import_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('shows both import cards and progress on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = (await tester.runAsync(() => createTestController()))!;
    addTearDown(() => tester.runAsync(() => closeTestController(controller)));
    controller.spotifyMatchTotal = 4;
    controller.spotifyMatchDone = 2;
    controller.spotifyMatching = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SpotifyImportPanel(controller: controller)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Importar de Spotify'), findsOneWidget);
    expect(find.text('Archivo de datos'), findsOneWidget);
    expect(find.text('Lista pública'), findsOneWidget);
    expect(find.text('Elegir archivo'), findsOneWidget);
    expect(find.text('Importar enlace'), findsOneWidget);
    expect(find.textContaining('Emparejando'), findsNothing);
    expect(find.text('Encontradas: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
