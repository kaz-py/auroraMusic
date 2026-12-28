import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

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

  testWidgets('music bar corners persist and reset to the theme', (
    tester,
  ) async {
    await harness.mount(tester, const Size(800, 900));
    await tester.tap(find.byIcon(Icons.tune).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('settings-search')),
      'Barra de música',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barra de música').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recta'));
    await tester.pumpAndSettle();
    final prefs = harness.controller.preferences;
    expect(prefs.getDouble('miniPlayerRadius'), 0);
    await tester.tap(find.text('Del tema'));
    await tester.pumpAndSettle();
    expect(prefs.containsKey('miniPlayerRadius'), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('experimental playback setting is visible and responds', (
    tester,
  ) async {
    await harness.mount(tester, const Size(800, 900));
    await tester.tap(find.byIcon(Icons.tune).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reproducción').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reproducción').first);
    await tester.pumpAndSettle();
    final switchFinder = find.ancestor(
      of: find.text('Descargar mientras se reproduce').last,
      matching: find.byType(SwitchListTile),
    );
    expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNotNull);
    await tester.ensureVisible(
      find.text('Descargar mientras se reproduce').last,
    );
    await tester.tap(find.text('Descargar mientras se reproduce').last);
    await tester.pumpAndSettle();

    expect(harness.controller.experimentalProgressivePlayback, isTrue);
    expect(harness.source.applied, isTrue);
    expect(
      harness.controller.preferences.getBool('experimentalProgressivePlayback'),
      isTrue,
    );
    expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('experimental playback setting explains unsupported sources', (
    tester,
  ) async {
    harness.source.supported = false;
    await harness.mount(tester, const Size(800, 900));
    await tester.tap(find.byIcon(Icons.tune).last);
    await tester.pumpAndSettle();
    expect(find.text('Descargar mientras se reproduce'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('profile menu opens from the photo and jumps to a category', (
    tester,
  ) async {
    await harness.mount(tester, const Size(1200, 800));
    await tester.tap(find.byTooltip('Perfil y ajustes').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-menu-header')), findsOneWidget);
    for (final label in ['Perfil', 'Ajustes', 'Apariencia', 'Acerca de']) {
      expect(find.text(label), findsWidgets);
    }
    await tester.tap(find.text('Cuenta y servicios').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-menu-header')), findsNothing);
    // The «Cuenta» section arrives expanded with its content.
    expect(
      find.textContaining('Los servicios en la nube no están configurados'),
      findsOne,
    );
    await tester.tap(find.byTooltip('Perfil y ajustes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acerca de').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Tu biblioteca permanece'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings sections are collapsible, lazy and searchable', (
    tester,
  ) async {
    await harness.mount(tester, const Size(1200, 800));
    await tester.tap(find.byTooltip('Perfil y ajustes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apariencia').last);
    await tester.pumpAndSettle();
    // Only the first section of the category is expanded.
    expect(find.text('Temas'), findsOneWidget);
    expect(find.text('Reducir movimiento'), findsNothing);
    await tester.tap(find.text('Movimiento').first);
    await tester.pumpAndSettle();
    expect(find.text('Reducir movimiento'), findsOneWidget);
    // Collapsing it again removes it from the tree.
    await tester.tap(find.text('Movimiento').first);
    await tester.pumpAndSettle();
    expect(find.text('Reducir movimiento'), findsNothing);
    // Accent-insensitive search across all categories.
    await tester.enterText(
      find.byKey(const ValueKey('settings-search')),
      'sueno',
    );
    await tester.pumpAndSettle();
    expect(find.text('Sueño'), findsOneWidget);
    expect(find.text('Movimiento'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('settings-search')),
      'zzzz',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-no-results')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings fit a narrow screen at 200 percent text', (
    tester,
  ) async {
    await harness.mount(tester, const Size(360, 740), scale: 2);
    await harness.openFromMoreViews(tester, 'Ajustes');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-search')), findsOneWidget);
    await tester.ensureVisible(find.text('Reproducción').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reproducción').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Discord settings show on desktop and stay disabled without a client id',
    (tester) async {
      await harness.mount(tester, const Size(320, 800), scale: 2);
      await harness.openFromMoreViews(tester, 'Ajustes');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Avanzado').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Avanzado').first);
      await tester.pumpAndSettle();
      final settingsScroll = find.byType(ListView).first;
      await tester.dragUntilVisible(
        find.text('Discord'),
        settingsScroll,
        const Offset(0, -300),
      );
      await tester.ensureVisible(find.text('Discord'));
      await tester.pumpAndSettle();
      // The first section of the category is already open: tapping would close it.
      if (find.text('Mostrar en Discord').evaluate().isEmpty) {
        await tester.tap(find.text('Discord'));
        await tester.pumpAndSettle();
      }
      await tester.dragUntilVisible(
        find.text('Mostrar en Discord'),
        settingsScroll,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      final toggle = find.ancestor(
        of: find.text('Mostrar en Discord'),
        matching: find.byType(SwitchListTile),
      );
      // Tests do not pass AURORA_DISCORD_CLIENT_ID: the build without a key.
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
      expect(
        find.textContaining('no incluye la clave de Discord'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
    // discordSupported looks at Platform: only Windows and Linux show it.
    skip: !(Platform.isWindows || Platform.isLinux),
  );

  testWidgets(
    'YouTube session settings explain local import and disable controls while busy',
    (tester) async {
      final controller = harness.controller;
      await harness.mount(tester, const Size(320, 800), scale: 2);
      await harness.openFromMoreViews(tester, 'Ajustes');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Avanzado').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Avanzado').first);
      await tester.pumpAndSettle();
      // Settings sections are collapsible: open the tools one.
      final settingsScroll = find.byType(ListView).first;
      await tester.dragUntilVisible(
        find.text('Herramientas, sesión y diagnóstico'),
        settingsScroll,
        const Offset(0, -300),
      );
      await tester.ensureVisible(
        find.text('Herramientas, sesión y diagnóstico'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Herramientas, sesión y diagnóstico'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Sesión de YouTube opcional sin importar'),
        settingsScroll,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Sesión de YouTube opcional sin importar'),
        findsOneWidget,
      );
      await tester.dragUntilVisible(
        find.textContaining('cookies.txt en formato Netscape'),
        settingsScroll,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(find.text('Eliminar sesión'), findsNothing);
      expect(
        find.textContaining('cookies.txt en formato Netscape'),
        findsOneWidget,
      );
      expect(find.textContaining('ni errores 429.'), findsOneWidget);
      await tester.dragUntilVisible(
        find.text('Importar sesión'),
        settingsScroll,
        const Offset(0, -350),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      controller.sessionBusy = true;
      controller.clearError();
      await tester.pumpAndSettle();
      final busyButton = find.ancestor(
        of: find.text('Procesando sesión…'),
        matching: find.byWidgetPredicate((widget) => widget is OutlinedButton),
      );
      expect(tester.widget<OutlinedButton>(busyButton).onPressed, isNull);
      expect(tester.takeException(), isNull);
      controller.sessionBusy = false;
      late File exported;
      await tester.runAsync(() async {
        exported = File(
          p.join(controller.supportDirectory.path, 'exported-cookies.txt'),
        );
        await exported.writeAsString(
          '# Netscape HTTP Cookie File\n.youtube.com\tTRUE\t/\tTRUE\t2147483647\tTEST\texample\n',
        );
        await controller.configureYouTubeSession(exported);
      });
      await tester.pumpAndSettle();
      final localCopy = File(controller.source.cookieFile!);
      await tester.dragUntilVisible(
        find.text('Sesión de YouTube configurada'),
        settingsScroll,
        const Offset(0, 200),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sesión de YouTube configurada'), findsOneWidget);
      await tester.dragUntilVisible(
        find.text('Reemplazar sesión'),
        settingsScroll,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(find.text('Eliminar sesión'), findsOneWidget);
      expect(find.textContaining(localCopy.path), findsNothing);
      controller.sessionBusy = true;
      controller.clearError();
      await tester.pumpAndSettle();
      final deleteButton = find.ancestor(
        of: find.text('Eliminar sesión'),
        matching: find.byWidgetPredicate((widget) => widget is TextButton),
      );
      expect(tester.widget<TextButton>(deleteButton).onPressed, isNull);
      controller.sessionBusy = false;
      controller.clearError();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Eliminar sesión'));
        for (
          var attempt = 0;
          attempt < 200 && controller.sessionBusy;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(controller.hasYouTubeSession, isFalse);
      expect(await tester.runAsync(localCopy.exists), isFalse);
      expect(await tester.runAsync(exported.exists), isTrue);
      expect(find.text('Eliminar sesión'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
