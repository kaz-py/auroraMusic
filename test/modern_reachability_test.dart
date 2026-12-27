import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/shell/presentation/modern_rail.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/features/shell/presentation/shell_sections.dart';
import 'package:aurora_music/main.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const _tracks = [
  Track(id: 'a', title: 'First track', artist: 'Artist', localPath: '/a.opus'),
  Track(id: 'b', title: 'Second track', artist: 'Artist', localPath: '/b.opus'),
  Track(id: 'c', title: 'Third track', artist: 'Artist', localPath: '/c.opus'),
];

/// Everything the removed Modern sidebar and session panel offered must keep
/// an entry point on desktop.
void main() {
  Future<AppController> pump(WidgetTester tester) async {
    final controller = (await tester.runAsync(
      () => createTestController(
        tracks: _tracks,
        audio: FakeAudio(),
        preferences: {'themeKind': 'modern'},
      ),
    ))!;
    addTearDown(
      () => tester.runAsync(() async {
        await controller.closed;
        if (await controller.supportDirectory.exists()) {
          await controller.supportDirectory.delete(recursive: true);
        }
      }),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    controller.queue = [..._tracks];
    controller.queueIndex = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [controllerProvider.overrideWith((ref) => controller)],
        child: const AuroraApp(),
      ),
    );
    await settle(tester);
    return controller;
  }

  int section(WidgetTester tester) =>
      tester.widget<ShellNav>(find.byType(ShellNav)).section;

  Future<void> openRailMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('modern-rail-profile')));
    await settle(tester);
  }

  testWidgets('the avatar menu reaches the views without a rail item', (
    tester,
  ) async {
    await pump(tester);
    for (final (label, id) in [
      ('Modo Vinilo', 4),
      ('Cola de reproducción', 5),
      ('Letras', 6),
      if (studioAvailable) ('Studio', studioSection),
      ('Descargar vídeos', 11),
    ]) {
      await openRailMenu(tester);
      await tester.tap(find.widgetWithText(PopupMenuItem<int>, label));
      await settle(tester);
      expect(section(tester), id, reason: label);
      tester.widget<ShellNav>(find.byType(ShellNav)).navigate(0);
      await settle(tester);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the rail opens the queue and vinyl mode', (tester) async {
    await pump(tester);
    final rail = find.byType(ModernRail);
    for (final height in [900.0, 720.0]) {
      tester.view.physicalSize = Size(1440, height);
      await settle(tester);
      for (final (label, id) in [('Cola', 5), ('Modo Vinilo', 4)]) {
        final item = find.descendant(
          of: rail,
          matching: find.bySemanticsLabel(label),
        );
        expect(item.hitTestable(), findsOneWidget, reason: '$label $height');
        await tester.tap(item);
        await settle(tester);
        expect(section(tester), id, reason: label);
        final semantics = tester.widgetList<Semantics>(
          find.descendant(of: rail, matching: find.byType(Semantics)),
        );
        expect(
          semantics
              .where((w) => w.properties.label == label)
              .map((w) => w.properties.selected),
          contains(true),
        );
        tester.widget<ShellNav>(find.byType(ShellNav)).navigate(0);
        await settle(tester);
      }
      // Nothing of the rail is pushed out of the window.
      final profile = find.byKey(const ValueKey('modern-rail-profile'));
      expect(tester.getRect(profile).bottom, lessThanOrEqualTo(height));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the avatar menu still opens the account menu', (tester) async {
    await pump(tester);
    await openRailMenu(tester);
    await tester.tap(find.text('Perfil y cuenta').last);
    await settle(tester);
    expect(find.byKey(const ValueKey('profile-menu-header')), findsOneWidget);
  });

  testWidgets('rail, library and cover menu keep the rest', (tester) async {
    await pump(tester);
    // Mini window (Windows only): from the song menu on the player cover.
    await tester.tap(find.bySemanticsLabel(RegExp('Opciones de la canción')));
    await settle(tester);
    expect(
      find.text('Abrir el mini reproductor'),
      WindowControls.supported ? findsOneWidget : findsNothing,
    );
    expect(find.text('Abrir Modo Vinilo'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    // Collections and the Spotify import live in the library.
    tester.widget<ShellNav>(find.byType(ShellNav)).navigate(2);
    await settle(tester);
    expect(find.text('Crear lista'), findsWidgets);
    expect(find.text('Importar de Spotify'), findsOneWidget);
    expect(find.byType(ModernRail), findsOneWidget);
  });

  testWidgets(
    'the queue row menu empties the queue and the panel keeps sleep',
    (tester) async {
      final controller = await pump(tester);
      tester.widget<ShellNav>(find.byType(ShellNav)).navigate(4);
      await settle(tester);
      expect(find.text('Sueño: apagado'), findsOneWidget);
      await tester.tap(
        find.text('Third track').last,
        buttons: kSecondaryButton,
      );
      await settle(tester);
      await tester.tap(find.text('Vaciar la cola'));
      await settle(tester);
      expect(controller.queue.map((t) => t.id), ['a']);
    },
  );
}

/// The player pages animate without end, so `pumpAndSettle` is not usable.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
