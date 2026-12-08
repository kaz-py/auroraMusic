import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_page.dart';
import 'package:aurora_music/shared/theme/atelier_theme.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';

import 'studio_fakes.dart';

typedef _ThemeBuilder = ThemeData Function(Brightness brightness, Color accent);

const _accent = Color(0xffe86927);

final _themes = <String, _ThemeBuilder>{
  'atelier': auroraTheme,
  'modern': modernTheme,
  'brasa': brasaTheme,
  'slush': slushTheme,
};

void main() {
  setUpAll(() async {
    for (final font in {
      'Inter': 'assets/fonts/inter/Inter-Variable.ttf',
      'Newsreader': 'assets/fonts/newsreader/Newsreader-Variable.ttf',
      'Plus Jakarta Sans':
          'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
      'Fraunces': 'assets/fonts/fraunces/Fraunces-Variable.ttf',
      'DM Sans': 'assets/fonts/dm_sans/DMSans-Variable.ttf',
      'DM Mono': 'assets/fonts/dm_mono/DMMono-Regular.ttf',
      'Bricolage Grotesque':
          'assets/fonts/bricolage_grotesque/BricolageGrotesque-Variable.ttf',
      'Aurora Symbols':
          'assets/fonts/material_symbols_outlined/MaterialSymbolsOutlined.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });

  for (final entry in _themes.entries) {
    for (final size in const [Size(1440, 900), Size(1024, 700)]) {
      testWidgets('${entry.key} Studio fits ${size.width.toInt()} x1.3', (
        tester,
      ) async {
        final backend = FakeMixerBackend();
        final controller = testStudioController(
          backend,
          pollInterval: const Duration(seconds: 1),
        );
        addTearDown(() {
          if (controller.active) controller.dispose();
        });
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(_app(entry.value, controller));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(controller.active, isTrue);
        await controller.load(MixerDeck.a, studioTrackA);
        await controller.load(MixerDeck.b, studioTrackB);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('studio-deck-a')), findsOneWidget);
        expect(find.byKey(const ValueKey('studio-deck-b')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('studio-mixer-center')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('studio-browser')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('Studio stacks without overflow at 360 x 740 and 1.3', (
    tester,
  ) async {
    final backend = FakeMixerBackend();
    final controller = testStudioController(
      backend,
      pollInterval: const Duration(seconds: 1),
    );
    addTearDown(() {
      if (controller.active) controller.dispose();
    });
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app(auroraTheme, controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await controller.load(MixerDeck.a, studioTrackA);
    await controller.load(MixerDeck.b, studioTrackB);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('studio-deck-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio-deck-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio-browser')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('keyboard drives play, cue and the crossfader', (tester) async {
    final backend = FakeMixerBackend();
    final controller = testStudioController(
      backend,
      pollInterval: const Duration(seconds: 1),
    );
    addTearDown(() {
      if (controller.active) controller.dispose();
    });
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(auroraTheme, controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(backend.playCalls, contains(MixerDeck.a));

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(backend.playCalls, contains(MixerDeck.b));

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    await tester.pump();
    expect(backend.cueCalls, [MixerDeck.a, MixerDeck.b]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(backend.crossfaderCalls.last.$1, closeTo(.05, .0001));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(backend.crossfaderCalls.last.$1, closeTo(-.05, .0001));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('leaving with a recording asks for confirmation', (tester) async {
    final backend = FakeMixerBackend();
    final controller = testStudioController(
      backend,
      pollInterval: const Duration(seconds: 1),
    );
    var closed = 0;
    addTearDown(() {
      if (controller.active) controller.dispose();
    });
    tester.view.physicalSize = const Size(1024, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(auroraTheme, controller, onClose: () => closed++),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    // Recording touches the filesystem, which needs the real async zone.
    await tester.runAsync(() => controller.toggleRecording());
    await tester.pump();
    expect(controller.isRecording, isTrue);

    await tester.tap(find.byKey(const ValueKey('studio-exit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('studio-record-confirm')), findsOneWidget);

    await tester.tap(find.text('Seguir grabando'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(closed, 0);
    expect(controller.isRecording, isTrue);

    await tester.tap(find.byKey(const ValueKey('studio-exit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Detener y salir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(closed, 1);
    expect(backend.stopRecordingCalls, 1);
    expect(backend.stopCalls, 1);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Widget _app(
  _ThemeBuilder build,
  StudioController controller, {
  VoidCallback? onClose,
}) => MaterialApp(
  theme: build(Brightness.light, _accent),
  home: Scaffold(
    body: StudioPage(
      createController: () => controller,
      library: () => const [studioTrackA, studioTrackB],
      search: (query) async => const [studioTrackA],
      onClose: onClose ?? () {},
    ),
  ),
);
