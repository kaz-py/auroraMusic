import 'package:aurora_music/features/library/presentation/artist_mode.dart';
import 'package:aurora_music/features/jam/presentation/jam_page.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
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

  for (final size in [
    const Size(320, 700),
    const Size(800, 900),
    const Size(1440, 900),
  ]) {
    testWidgets('Navigation works without overflow at ${size.width} dp', (
      tester,
    ) async {
      await harness.mount(tester, size);
      // The 800 dp rail has icons only: the destination is named by tooltip.
      expect(
        (size.width >= 600 && size.width < 900
                ? find.byTooltip('Inicio')
                : find.text('Inicio'))
            .first,
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      if (size.width >= 600) {
        await tester.tap(find.byTooltip('Buscar').first);
      } else {
        await tester.tap(find.byTooltip('Buscar música').last);
      }
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (size.width == 320) {
        await tester.enterText(find.byType(TextField), 'sin coincidencias');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(find.text('Sin resultados'), findsOneWidget);
        harness.controller.searchResults = [harness.controller.tracks.first];
        harness.controller.clearError();
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'ab');
        await tester.pumpAndSettle();
        expect(harness.controller.searchResults, [
          harness.controller.tracks.first,
        ]);
        expect(
          find.text(harness.controller.tracks.first.title),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('600px-high desktop navigation stays scroll-safe and routes', (
    tester,
  ) async {
    await harness.mount(tester, const Size(1100, 600));
    expect(tester.takeException(), isNull);
    for (final destination in [
      'Buscar',
      'Biblioteca',
      'Descargas locales',
      'Modo Vinilo',
      'Cola de reproducción',
      'Ajustes',
    ]) {
      await tester.ensureVisible(find.byTooltip(destination).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(destination).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: destination);
    }
    await tester.ensureVisible(find.byTooltip('Letras').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Letras').first);
    await tester.pumpAndSettle();
    expect(find.byType(ArtistModePage), findsOneWidget);
    await tester.tap(find.byTooltip('Salir del modo letra'));
    await tester.pumpAndSettle();
    expect(find.byType(ArtistModePage), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('desktop places DJ immediately after Search and exposes Jam', (
    tester,
  ) async {
    await harness.mount(tester, const Size(1000, 900));
    final search = tester.getCenter(find.byTooltip('Buscar'));
    final dj = tester.getCenter(find.byTooltip('DJ'));
    final library = tester.getCenter(find.byTooltip('Biblioteca'));
    expect(dj.dy, greaterThan(search.dy));
    expect(dj.dy, lessThan(library.dy));
    expect(find.byTooltip('Jam'), findsOneWidget);
    await tester.tap(find.byTooltip('DJ'));
    await tester.pumpAndSettle();
    expect(find.text('Descubre tu próxima canción'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Jam mounts lazily and keeps its State across navigation', (
    tester,
  ) async {
    await harness.mount(tester, const Size(1000, 900));
    expect(find.byType(JamPage, skipOffstage: false), findsNothing);
    expect(harness.source.searchQueries, isEmpty);
    await tester.tap(find.byTooltip('Jam'));
    await tester.pumpAndSettle();
    final firstState = tester.state(find.byType(JamPage));
    await tester.tap(find.byTooltip('Inicio'));
    await tester.pumpAndSettle();
    expect(find.byType(JamPage), findsNothing);
    expect(
      tester.state(find.byType(JamPage, skipOffstage: false)),
      same(firstState),
    );
    await tester.tap(find.byTooltip('Jam'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(JamPage)), same(firstState));
    expect(harness.source.searchQueries, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mobile navigation has five destinations and settings shortcut', (
    tester,
  ) async {
    await harness.mount(tester, const Size(320, 700), scale: 2);
    // Atelier: four tabs and «Más» (the rest of the views, in the sheet).
    for (final tooltip in [
      'Inicio',
      'Buscar música',
      'Biblioteca',
      'Descargas locales',
      'Más vistas',
    ]) {
      expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
    }
    ShellNav shell() => tester.widget<ShellNav>(find.byType(ShellNav));
    await harness.openFromMoreViews(tester, 'DJ');
    expect(find.text('Descubre tu próxima canción'), findsOneWidget);
    expect(shell().section, 8);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    expect(find.text('Modo Vinilo'), findsOneWidget);
    expect(find.text('Jam'), findsOneWidget);
    expect(find.text('Cola de reproducción'), findsOneWidget);
    expect(find.text('Letras'), findsOneWidget);
    await tester.tap(find.text('Modo Vinilo'));
    await tester.pumpAndSettle();
    // The mobile player brings its own footer: no bottom bar.
    expect(shell().section, 4);
    shell().navigate(0);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Más vistas'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cola de reproducción'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('No hay canciones en la cola'),
      find.byType(ListView).first,
      const Offset(0, -250),
    );
    expect(find.text('No hay canciones en la cola'), findsOneWidget);
    await harness.openFromMoreViews(tester, 'Letras');
    expect(find.byType(ArtistModePage), findsOneWidget);
    await tester.tap(find.byTooltip('Salir del modo letra'));
    await tester.pumpAndSettle();
    expect(find.byType(ArtistModePage), findsNothing);
    await harness.openFromMoreViews(tester, 'Ajustes');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cuenta y servicios').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuenta y servicios').first);
    await tester.pumpAndSettle();
    expect(find.text('Perfil'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
