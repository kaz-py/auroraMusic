import 'dart:io';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_files.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_eq_chart.dart';
import 'package:aurora_music/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const _song = Track(
  id: 'song',
  title: 'Barro',
  artist: 'Tierra Fina',
  album: 'Barro',
  duration: Duration(minutes: 3),
  pageUrl: 'https://youtu.be/song',
);

void main() {
  late AppController app;
  late ProviderContainer container;
  late File file;

  setUp(() async {
    app = await createTestController(
      tracks: [_song],
      preferences: {'themeKind': 'modern'},
    );
    file = File('${app.supportDirectory.path}/song.opus')
      ..writeAsBytesSync(List.filled(2048, 0));
    app.downloads = [
      DownloadJob(
        id: 'done',
        track: _song,
        status: DownloadStatus.completed,
        localPath: file.path,
      ),
      DownloadJob(
        id: 'running',
        track: const Track(id: 'b', title: 'Satélite', artist: 'Neón Sur'),
        status: DownloadStatus.downloading,
        progress: .2,
      ),
    ];
    container = ProviderContainer(
      overrides: [controllerProvider.overrideWith((ref) => app)],
    );
  });

  tearDown(() async {
    container.dispose();
    await app.closed;
    if (await app.supportDirectory.exists()) {
      await app.supportDirectory.delete(recursive: true);
    }
  });

  Future<void> open(WidgetTester tester, Size size, int section) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AuroraApp()),
    );
    await tester.pump(const Duration(milliseconds: 500));
    tester.widget<ShellNav>(find.byType(ShellNav)).navigate(section);
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final size in const [Size(1440, 900), Size(360, 740)]) {
    testWidgets('downloads: both tabs fit ${size.width}', (tester) async {
      await open(tester, size, 3);
      expect(find.text('En curso'), findsOneWidget);
      expect(find.text('20 %, audio'), findsOneWidget);
      await tester.tap(find.text('Descargar vídeos'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text('Tus vídeos descargados aparecerán aquí.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('equalizer: the board fits ${size.width}', (tester) async {
      await open(tester, size, 13);
      expect(find.byType(ModernEqChart), findsOneWidget);
      expect(find.text('Guardar preset'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('downloaded files keep play, delete and filter', (tester) async {
    await open(tester, const Size(1440, 900), 3);
    expect(find.byType(ModernFileRow), findsOneWidget);
    await tester.tap(find.byTooltip('Más acciones de Barro'));
    await tester.pumpAndSettle();
    expect(find.text('Reproducir'), findsOneWidget);
    await tester.tap(find.text('Eliminar archivo descargado'));
    await tester.pumpAndSettle();
    expect(find.text('Eliminar descarga'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filtrar descargas'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'nada');
    await tester.pumpAndSettle();
    expect(find.byType(ModernFileRow), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dragging a handle moves the band and turns the EQ on', (
    tester,
  ) async {
    await open(tester, const Size(1440, 900), 13);
    expect(app.eq.enabled, isFalse);
    final before = app.eq.bands[2];
    await tester.drag(find.text('3'), const Offset(60, -50));
    await tester.pump(const Duration(milliseconds: 500));
    expect(app.eq.enabled, isTrue);
    expect(app.eq.bands[2].frequency, greaterThan(before.frequency));
    expect(app.eq.bands[2].gainDb, greaterThan(0));
    expect(find.text('Banda 3'), findsOneWidget);
    await tester.tap(find.text('Reiniciar banda'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(app.eq.bands[2], before);
    await tester.tap(find.byTooltip('Elegir preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    expect(find.text('Preset: Rock'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
