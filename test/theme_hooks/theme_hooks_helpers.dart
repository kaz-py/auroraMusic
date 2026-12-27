import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';

/// Builds [build] once under a plain [MaterialApp] and returns its result.
Future<T> buildWithContext<T>(
  WidgetTester tester,
  T Function(BuildContext context) build,
) async {
  late T result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          result = build(context);
          return const SizedBox();
        },
      ),
    ),
  );
  return result;
}

/// Every theme kind must have a hook entry.
void expectCoversAllThemes(Map<AuroraThemeKind, Object> registry) {
  for (final kind in AuroraThemeKind.values) {
    expect(registry.containsKey(kind), isTrue, reason: 'missing $kind');
  }
}

/// Asserts every theme's `buildPage` returns the default layout [T]. Themes
/// in [redesigned] own their page and must not return it.
void defaultLayoutTest<D, T extends Widget, H>(
  String name,
  Map<AuroraThemeKind, H> registry,
  Widget Function(H theme, BuildContext context) build, {
  Set<AuroraThemeKind> redesigned = const {},
}) {
  testWidgets('every $name theme renders the default layout', (tester) async {
    expectCoversAllThemes(registry as Map<AuroraThemeKind, Object>);
    for (final kind in AuroraThemeKind.values) {
      final widget = await buildWithContext<Widget>(
        tester,
        (context) => build(registry[kind] as H, context),
      );
      expect(
        widget,
        redesigned.contains(kind) ? isNot(isA<T>()) : isA<T>(),
        reason: '$kind',
      );
    }
  });
}

/// Asserts every theme's page hook returns exactly what `buildDefault` builds
/// (pages whose state stays in the widget hand the default layout over as a
/// builder). Themes in [redesigned] own their page and must not return it.
void buildDefaultTest<H>(
  String name,
  Map<AuroraThemeKind, H> registry,
  Widget Function(H theme, BuildContext context, WidgetBuilder buildDefault)
  build, {
  Set<AuroraThemeKind> redesigned = const {},
}) {
  testWidgets('every $name theme renders the default layout', (tester) async {
    expectCoversAllThemes(registry as Map<AuroraThemeKind, Object>);
    const marker = SizedBox(key: ValueKey('default-layout'));
    for (final kind in AuroraThemeKind.values) {
      final widget = await buildWithContext<Widget>(
        tester,
        (context) => build(registry[kind] as H, context, (_) => marker),
      );
      expect(
        widget,
        redesigned.contains(kind) ? isNot(same(marker)) : same(marker),
        reason: '$kind',
      );
    }
  });
}
