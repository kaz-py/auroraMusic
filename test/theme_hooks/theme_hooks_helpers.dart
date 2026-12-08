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
