import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_page.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_groups.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_page.dart';
import 'package:aurora_music/features/shell/presentation/modern_header.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';

import 'support/ui_harness.dart';

/// Index of the Modern group with [label].
int _groupIndex(String label) =>
    modernSettingsGroups.indexWhere((g) => g.label == label);

void main() {
  test('legacy settings tabs open the Modern group that holds them', () {
    expect(
      modernGroupForLegacyTab(0),
      _groupIndex('Apariencia'),
      reason: 'Apariencia',
    );
    // Reproducción (legacy tab 1) holds the sleep timer.
    expect(
      modernGroupForLegacyTab(1),
      _groupIndex('Cola y reproducción automática'),
    );
    expect(
      modernGroupForLegacyTab(3),
      _groupIndex('Cuenta y servicios'),
      reason: 'profile menu',
    );
    expect(
      modernGroupForLegacyTab(4),
      _groupIndex('Atajos'),
      reason: 'Avanzado',
    );
    expect(modernGroupForLegacyTab(99), 0, reason: 'unknown tab');
  });

  late UiHarness harness;

  setUpAll(() async {
    await loadUiFonts();
    harness = await UiHarness.create();
  });

  tearDownAll(() async {
    await harness.dispose();
  });

  testWidgets(
    'Modern settings keep the sleep timer and mini player reachable',
    (tester) async {
      await tester.runAsync(() async {
        harness.controller.setThemeKind('modern');
        harness.controller.setThemeMode(ThemeMode.dark);
      });
      await harness.mount(tester, const Size(1440, 900), animated: true);
      // Settings is an unlabelled icon at the foot of the Modern rail.
      tester.widget<ShellNav>(find.byType(ShellNav)).navigate(7);
      await tester.pump(const Duration(seconds: 1));

      // The page draws the only heading: the shell adds none above it.
      expect(find.byType(ModernPageHeader), findsNothing);

      // The account page opens inside the shell and closes back.
      await tester.tap(find.text('Cuenta y servicios').first);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('settings-open-account')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ModernProfilePage), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      await tester.tap(find.byKey(const ValueKey('account-back')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ModernProfilePage), findsNothing);

      await tester.tap(find.text('Cola y reproducción automática').first);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Temporizador de sueño'), findsOneWidget);

      await tester.tap(find.text('Apariencia').first);
      await tester.pump(const Duration(seconds: 1));
      // The settings list is lazy: rows below the fold are built only once
      // scrolled into view. Scroll the page itself, not the sidebar.
      final pageScroll = find
          .descendant(
            of: find.byType(ModernSettingsPage),
            matching: find.byType(Scrollable),
          )
          .last; // The first one is the navigation column.
      // The mini player exists only where the window controls do (Windows).
      if (WindowControls.supported) {
        await tester.scrollUntilVisible(
          find.widgetWithText(SwitchListTile, 'Mini reproductor'),
          300,
          scrollable: pageScroll,
        );
      }
      expect(
        find.text('Mini reproductor'),
        WindowControls.supported ? findsWidgets : findsNothing,
        reason: Platform.operatingSystem,
      );
      if (WindowControls.traySupported) {
        await tester.scrollUntilVisible(
          find.text('Ventana y bandeja'),
          300,
          scrollable: pageScroll,
        );
      }
      expect(
        find.text('Ventana y bandeja'),
        WindowControls.traySupported ? findsWidgets : findsNothing,
        reason: Platform.operatingSystem,
      );
    },
  );
}
