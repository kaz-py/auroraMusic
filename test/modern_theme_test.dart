import 'dart:io';
import 'dart:ui' as ui;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/main.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  setUpAll(() async {
    for (final font in {
      'Inter': 'assets/fonts/inter/Inter-Variable.ttf',
      'Bagel Fat One': 'assets/fonts/bagel_fat_one/BagelFatOne-Regular.ttf',
      'Newsreader': 'assets/fonts/newsreader/Newsreader-Variable.ttf',
      'Plus Jakarta Sans':
          'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
      'Aurora Symbols':
          'assets/fonts/material_symbols_outlined/MaterialSymbolsOutlined.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });

  group('Modern without fills', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets(
        '${brightness.name}: card, buttons, chip and field are transparent',
        (tester) async {
          final theme = modernTheme(brightness, const Color(0xff6ea8ff));
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Column(
                  children: [
                    ModernCard(child: const Text('tarjeta')),
                    FilledButton(onPressed: () {}, child: const Text('uno')),
                    OutlinedButton(onPressed: () {}, child: const Text('dos')),
                    const Chip(label: Text('chip')),
                    const TextField(),
                  ],
                ),
              ),
            ),
          );

          final card =
              tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: find.byType(ModernCard),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration;
          expect(card.color, Colors.transparent);
          expect(card.border, isNotNull);
          expect(card.boxShadow, isNull);

          expect(theme.cardTheme.color, Colors.transparent);
          final filled = theme.filledButtonTheme.style!;
          expect(filled.backgroundColor!.resolve({}), Colors.transparent);
          expect(filled.side!.resolve({}), isNotNull);
          for (final style in [filled, theme.textButtonTheme.style!]) {
            final ink = style.foregroundColor!.resolve({})!.computeLuminance();
            for (final color in [
              theme.colorScheme.surface,
              theme.colorScheme.surfaceContainerLow,
              theme.colorScheme.surfaceContainerHighest,
            ]) {
              final bg = color.computeLuminance();
              final ratio = (ink + .05) / (bg + .05);
              expect(ratio < 1 ? 1 / ratio : ratio, greaterThanOrEqualTo(4.5));
            }
          }
          expect(
            theme.elevatedButtonTheme.style!.backgroundColor!.resolve({}),
            Colors.transparent,
          );
          expect(
            theme.outlinedButtonTheme.style!.backgroundColor!.resolve({}),
            Colors.transparent,
          );
          expect(
            theme.textButtonTheme.style!.overlayColor!.resolve({}),
            Colors.transparent,
          );
          expect(theme.chipTheme.backgroundColor, Colors.transparent);
          expect(theme.chipTheme.selectedColor, Colors.transparent);
          expect(theme.chipTheme.side, isNotNull);
          final segmented = theme.segmentedButtonTheme.style!;
          expect(segmented.backgroundColor!.resolve({}), Colors.transparent);
          expect(
            segmented.backgroundColor!.resolve({WidgetState.selected}),
            Colors.transparent,
          );
          expect(theme.inputDecorationTheme.filled, isFalse);
          expect(theme.inputDecorationTheme.fillColor, Colors.transparent);
        },
      );
    }

    testWidgets('ModernGlass is transparent unless a fill is passed', (
      tester,
    ) async {
      final theme = modernTheme(Brightness.dark, const Color(0xff6ea8ff));
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Column(
              children: [
                ModernGlass(child: Text('sin relleno')),
                ModernGlass(fill: Colors.black, child: Text('con relleno')),
              ],
            ),
          ),
        ),
      );
      BoxDecoration decoration(int index) =>
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(ModernGlass).at(index),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration(0).color, Colors.transparent);
      expect(decoration(1).color, Colors.black);
    });
  });

  for (final kind in ['modern', 'brasa']) {
    for (final mode in ['light', 'dark']) {
      testWidgets('$kind $mode renders the main screens without errors', (
        tester,
      ) async {
        final controller = (await tester.runAsync(
          () => createTestController(
            preferences: {'themeKind': kind, 'themeMode': mode},
            tracks: [
              for (var i = 0; i < 40; i++)
                Track(
                  id: 'bulk$i',
                  title: 'Canción de relleno $i',
                  artist: 'Artista $i',
                  pageUrl: 'https://www.youtube.com/watch?v=bulk$i',
                  duration: const Duration(minutes: 3),
                ),

              Track(
                id: 'one',
                title: 'Una canción con un título muy largo',
                artist: 'Un artista',
                pageUrl: 'https://www.youtube.com/watch?v=test-one',
                duration: Duration(minutes: 4),
              ),
              Track(
                id: 'two',
                title: 'Otra canción',
                artist: 'Aurora',
                pageUrl: 'https://www.youtube.com/watch?v=test-two',
                duration: Duration(minutes: 3),
              ),
            ],
          ),
        ))!;
        addTearDown(() async {
          await tester.runAsync(() async {
            await controller.closed;
            if (await controller.supportDirectory.exists()) {
              await controller.supportDirectory.delete(recursive: true);
            }
          });
        });
        final container = ProviderContainer(
          overrides: [controllerProvider.overrideWith((ref) => controller)],
        );
        container.read(controllerProvider);
        addTearDown(container.dispose);
        for (final size in [const Size(1440, 900), const Size(390, 800)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const RepaintBoundary(
                key: ValueKey('shot'),
                child: AuroraApp(),
              ),
            ),
          );
          await settle(tester);
          expect(tester.takeException(), isNull);
          Future<void> shot(String name) => tester.runAsync(() async {
            final b = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('shot')),
            );
            final img = await b.toImage();
            final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
            await Directory('build/modern-review').create(recursive: true);
            await File(
              'build/modern-review/$kind-$name-$mode-${size.width.toInt()}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            img.dispose();
          });
          await shot('home');
          for (final label in [
            'Biblioteca',
            'Me gusta',
            'Artistas',
            'Ajustes',
            'Modo Vinilo',
            'Ecualizador',
          ]) {
            final f = find.text(label);
            if (f.evaluate().isEmpty) continue;
            await tester.tap(f.first);
            await settle(tester);
            expect(tester.takeException(), isNull);
            await shot(label.toLowerCase());
          }
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });
    }
  }
}
