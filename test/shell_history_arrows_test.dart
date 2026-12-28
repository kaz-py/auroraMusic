import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/shell/presentation/modern_rail.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('Modern top bar arrows walk the shell history', (tester) async {
    final controller = (await tester.runAsync(
      () => createTestController(preferences: {'themeKind': 'modern'}),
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
    await tester.pumpWidget(
      ProviderScope(
        overrides: [controllerProvider.overrideWith((ref) => controller)],
        child: const AuroraApp(),
      ),
    );
    await tester.pumpAndSettle();

    ShellNav nav() => tester.widget<ShellNav>(find.byType(ShellNav));
    IconButton arrow(String tip) => tester.widget<IconButton>(
      find.ancestor(of: find.byTooltip(tip), matching: find.byType(IconButton)),
    );
    Future<void> press(String tip) async {
      await tester.tap(find.byTooltip(tip));
      await tester.pumpAndSettle();
    }

    expect(arrow('Atrás').onPressed, isNull);
    expect(arrow('Adelante').onPressed, isNull);
    nav().navigate(2);
    await tester.pumpAndSettle();
    await press('Atrás');
    expect(nav().section, 0);
    await press('Adelante');
    expect(nav().section, 2);
    expect(find.byType(ModernRail), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
