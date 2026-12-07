import 'dart:async';

import 'package:aurora_music/core/models.dart';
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

  testWidgets(
    'typing never searches; a newer submission supersedes the pending one',
    (tester) async {
      await harness.mount(tester, const Size(800, 900));
      await tester.tap(find.byTooltip('Buscar').first);
      await tester.pumpAndSettle();
      final source = harness.source;
      source.pendingSearch = Completer<List<Track>>();
      await tester.enterText(find.byType(TextField), 'Me at the zoo');
      await tester.pump(const Duration(seconds: 1));
      expect(source.searchQueries, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(source.searchQueries, ['Me at the zoo']);
      await tester.enterText(find.byType(TextField), 'ab');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(seconds: 1));
      expect(harness.controller.searching, isTrue);
      expect(source.searchQueries, ['Me at the zoo', 'ab']);
      source.pendingSearch!.complete([harness.controller.tracks.first]);
      await tester.pumpAndSettle();
      expect(harness.controller.searching, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
