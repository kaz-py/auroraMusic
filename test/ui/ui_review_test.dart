import 'dart:io';
import 'dart:ui' as ui;

import 'package:aurora_music/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
    'review screenshots use test library data at desktop and mobile sizes',
    (tester) async {
      final controller = harness.controller;
      for (final font in {
        'Newsreader': 'assets/fonts/newsreader/Newsreader-Variable.ttf',
        'Plus Jakarta Sans':
            'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
        'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      }.entries) {
        await (FontLoader(
          font.key,
        )..addFont(rootBundle.load(font.value))).load();
      }
      await tester.runAsync(
        () => controller.playTrack(controller.tracks.first),
      );
      controller.playlists.add(
        const MusicPlaylist(
          id: 'review',
          name: 'Mi colección',
          trackIds: ['one', 'two'],
        ),
      );
      for (final size in [const Size(1440, 900), const Size(320, 800)]) {
        await harness.mount(tester, size);
        expect(tester.takeException(), isNull);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('ui-review')),
        );
        await tester.runAsync(() async {
          final snapshot = await boundary.toImage();
          final bytes = await snapshot.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final directory = Directory('build/ui-review');
          await directory.create(recursive: true);
          await File(
            '${directory.path}/home-${size.width.toInt()}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          snapshot.dispose();
        });
        // «Personalizar el DJ» lives in the DJ view (on mobile, in «Más»).
        if (size.width < 600) {
          await harness.openFromMoreViews(tester, 'DJ');
        } else {
          await tester.tap(find.byTooltip('DJ').first);
          await tester.pumpAndSettle();
        }
        await tester.dragUntilVisible(
          find.text('Personalizar el DJ'),
          find.byType(ListView).first,
          const Offset(0, -250),
        );
        await tester.ensureVisible(find.text('Personalizar el DJ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Personalizar el DJ'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final snapshot = await boundary.toImage();
          final bytes = await snapshot.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            'build/ui-review/dj-${size.width.toInt()}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          snapshot.dispose();
        });
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
