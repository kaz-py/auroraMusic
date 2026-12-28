import 'dart:async';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/main.dart';
import 'package:aurora_music/features/playback/presentation/themes/atelier/atelier_mini_player.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/song_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const _songs = [
  Track(
    id: 'a',
    title: 'Una canción con un título muy largo para el recorte',
    artist: 'Aurora',
  ),
  Track(
    id: 'b',
    title: 'Segunda',
    artist: 'Otro',
    pageUrl: 'https://youtu.be/abcdefghijk',
  ),
];

/// Entrada de la tarjeta de la canción (no del contenido que queda debajo: el
/// hero de Inicio de Atelier también lleva «Añadir a la cola»).
Finder inCard(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_SongCard'),
  matching: find.text(label),
);

void main() {
  for (final (size, scale) in const [
    (Size(1440, 900), 1.0),
    (Size(700, 640), 2.0),
  ]) {
    testWidgets(
      'la tarjeta de la canción ofrece las acciones y actúa (${size.width.toInt()} ×$scale)',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final c = (await tester.runAsync(
          () => createTestController(tracks: _songs),
        ))!;
        c.queue = [_songs.first];
        await tester.runAsync(() => c.playQueueAt(0));
        await c.audio.pause();
        final container = ProviderContainer(
          overrides: [controllerProvider.overrideWith((ref) => c)],
        );
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
          await tester.runAsync(() => closeTestController(c));
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const AuroraApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        await tester.tap(find.textContaining('Una canción con').last);
        await tester.pump(const Duration(seconds: 1));
        for (final label in [
          'Añadir a la cola',
          'Añadir a favoritos',
          'Compartir',
          'Abrir Modo Vinilo',
        ]) {
          expect(inCard(label), findsOneWidget, reason: label);
        }
        // «Cola de reproducción» también es una entrada de la barra lateral.
        expect(find.text('Cola de reproducción'), findsWidgets);
        expect(find.text('Reproducir a continuación'), findsNothing);
        expect(tester.takeException(), isNull);

        // Una acción cierra la tarjeta y actúa.
        final before = c.queue.length;
        await tester.tap(find.text('Añadir a favoritos'));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Compartir'), findsNothing);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        expect(c.favoriteIds, contains('a'));
        expect(c.queue.length, before);
      },
    );
  }

  group('móvil 360×640', () {
    Future<AppController> boot(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = (await tester.runAsync(
        () => createTestController(tracks: _songs),
      ))!;
      c.queue = [_songs.first];
      await tester.runAsync(() => c.playQueueAt(0));
      await c.audio.pause();
      final container = ProviderContainer(
        overrides: [controllerProvider.overrideWith((ref) => c)],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await tester.runAsync(() => closeTestController(c));
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AuroraApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      return c;
    }

    testWidgets(
      'pulsación larga en el mini abre la tarjeta dentro de la pantalla',
      (tester) async {
        await boot(tester);
        await tester.longPress(find.byType(AtelierMiniPlayer));
        await tester.pump(const Duration(seconds: 1));
        for (final label in [
          'Cola de reproducción',
          'Añadir a la cola',
          'Compartir',
          'Abrir Modo Vinilo',
        ]) {
          expect(inCard(label), findsOneWidget, reason: label);
        }
        expect(find.text('Reproducir a continuación'), findsNothing);
        expect(
          tester.getRect(find.text('Compartir')).bottom,
          lessThanOrEqualTo(640),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('con el ancla arriba la tarjeta se abre hacia abajo', (
      tester,
    ) async {
      final c = await boot(tester);
      showSongCard(
        tester.element(find.byType(Scaffold).first),
        c,
        _songs.first,
        const Offset(300, 40),
      );
      await tester.pump(const Duration(seconds: 1));
      for (final label in ['Añadir a la cola', 'Compartir']) {
        final r = tester.getRect(inCard(label));
        expect(r.top, greaterThan(40), reason: label);
        expect(r.bottom, lessThanOrEqualTo(640), reason: label);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('download targets the displayed song, not the playing song', (
      tester,
    ) async {
      final c = await boot(tester);
      showSongCard(
        tester.element(find.byType(Scaffold).first),
        c,
        _songs.last,
        const Offset(12, 48),
      );
      await tester.pump(const Duration(seconds: 1));
      final download = inCard('Descargar audio');
      expect(download, findsOneWidget);
      await tester.ensureVisible(download);
      await tester.runAsync(() async {
        final finished = Completer<void>();
        void onChange() {
          if (c.downloads.isNotEmpty && !c.downloads.single.isActive) {
            c.removeListener(onChange);
            finished.complete();
          }
        }

        c.addListener(onChange);
        await tester.tap(download);
        await finished.future.timeout(const Duration(seconds: 5));
      });
      await tester.pump(const Duration(seconds: 1));
      expect(c.downloads.single.track.id, 'b');
      expect(c.downloads.single.status, DownloadStatus.completed);
      expect(c.currentTrack?.id, 'a');
      expect(inCard('Descargar audio'), findsNothing);
    });

    testWidgets('un toque en el mini sigue abriendo el reproductor', (
      tester,
    ) async {
      await boot(tester);
      await tester.tap(find.byType(AtelierMiniPlayer));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Reproducir a continuación'), findsNothing);
      expect(find.byType(AtelierMiniPlayer), findsNothing);
    });
  });
}
