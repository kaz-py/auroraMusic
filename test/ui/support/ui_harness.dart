import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/main.dart';
import 'package:aurora_music/shared/widgets/home_introduction.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

const uiTestTracks = [
  Track(
    id: 'one',
    title: 'Una canción con un título muy largo para comprobar la interfaz',
    artist: 'Un artista con un nombre largo',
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
];

class TrackingAudio extends FakeAudio {
  bool analysisEnabled = true;
  @override
  void setVisualizationEnabled(bool enabled) => analysisEnabled = enabled;
}

class ProgressiveSource extends FakeSource {
  bool supported = true;
  bool? applied;

  @override
  bool get supportsExperimentalProgressivePlayback => supported;

  @override
  void setExperimentalProgressivePlayback(bool enabled) => applied = enabled;
}

/// Loads the fonts used by the Atelier theme into the test engine.
Future<void> loadUiFonts() async {
  for (final font in {
    'Newsreader': 'assets/fonts/newsreader/Newsreader-Variable.ttf',
    'Plus Jakarta Sans':
        'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
    'monospace': 'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
    'Aurora Symbols':
        'assets/fonts/material_symbols_outlined/MaterialSymbolsOutlined.ttf',
    'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
  }.entries) {
    await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
  }
}

/// Shared app, controller and widget harness for the split UI tests.
class UiHarness {
  UiHarness(this.controller, this.container, this.audio, this.source);

  final AppController controller;
  final ProviderContainer container;
  final TrackingAudio audio;
  final ProgressiveSource source;

  static Future<UiHarness> create() async {
    studioClock = () => DateTime(2026, 10, 18, 2, 30);
    final audio = TrackingAudio();
    final source = ProgressiveSource();
    final controller = await createTestController(
      audio: audio,
      source: source,
      tracks: uiTestTracks,
    );
    final container = ProviderContainer(
      overrides: [controllerProvider.overrideWith((ref) => controller)],
    );
    container.read(controllerProvider);
    return UiHarness(controller, container, audio, source);
  }

  Future<void> dispose() async {
    container.dispose();
    await controller.closed;
    if (await controller.supportDirectory.exists()) {
      await controller.supportDirectory.delete(recursive: true);
    }
  }

  // [animated]: leaves the system animations running (the spectrum analysis
  // requires them); the vinyl spins forever, so it never "settles".
  Future<void> mount(
    WidgetTester tester,
    Size size, {
    double scale = 1,
    bool animated = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
            // The mini vinyl spins forever while playing: without animations
            // the spin stops and pumpAndSettle finishes.
            disableAnimations: !animated,
          ),
          child: const RepaintBoundary(
            key: ValueKey('ui-review'),
            child: AuroraApp(),
          ),
        ),
      ),
    );
    animated
        ? await tester.pump(const Duration(milliseconds: 500))
        : await tester.pumpAndSettle();
  }

  // Mobile without a rail: queue, lyrics and EQ come from the "More views" menu.
  Future<void> openFromMoreViews(WidgetTester tester, String view) async {
    await tester.tap(find.byTooltip('Más vistas'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // At 200 % text the sheet overflows the screen and scrolls.
    await tester.ensureVisible(find.text(view).last);
    await tester.pump();
    await tester.tap(find.text(view).last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    final outer = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(target, 240, scrollable: outer);
    await tester.pumpAndSettle();
  }
}
