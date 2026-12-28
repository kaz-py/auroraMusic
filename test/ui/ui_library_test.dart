import 'dart:io';

import 'package:aurora_music/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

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

  testWidgets('200 percent text remains usable on a narrow screen', (
    tester,
  ) async {
    final controller = harness.controller;
    await tester.runAsync(
      () => controller.toggleFavorite(
        controller.tracks.firstWhere((track) => track.id == 'one'),
      ),
    );
    await harness.mount(tester, const Size(320, 800), scale: 2);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.library_music_outlined).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Me gusta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me gusta'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Una canción con un título muy largo para comprobar la interfaz',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Descargas locales').last);
    await tester.pumpAndSettle();
    expect(find.text('Carpeta de descargas'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cambiar carpeta'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Cambiar carpeta'), findsOneWidget);
    final openLabel = controller.canConfigureDownloadDirectory
        ? 'Explorador Windows'
        : 'Abrir carpeta';
    await tester.scrollUntilVisible(
      find.text(openLabel),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text(openLabel), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.ancestor(
              of: find.text(openLabel),
              matching: find.byWidgetPredicate(
                (widget) => widget is FilledButton,
              ),
            ),
          )
          .onPressed,
      isNotNull,
    );
    expect(find.text(controller.downloadsDirectoryPath), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Deleting a completed download requires confirmation and keeps collections',
    (tester) async {
      final controller = harness.controller;
      late File file;
      late DownloadJob job;
      await tester.runAsync(() async {
        final directory = Directory(
          p.join(controller.supportDirectory.path, 'downloads'),
        );
        await directory.create(recursive: true);
        file = File(p.join(directory.path, 'one.mp3'));
        await file.writeAsBytes([1, 2, 3]);
        final track = controller.tracks
            .firstWhere((track) => track.id == 'one')
            .copyWith(localPath: file.path);
        job = DownloadJob(
          id: 'download-one',
          track: track,
          status: DownloadStatus.completed,
          progress: 1,
          localPath: file.path,
        );
        await controller.database.saveDownload(job);
        controller.downloads.add(job);
        await controller.toggleFavorite(track);
        await controller.createPlaylist('Mi lista');
        await controller.addToPlaylist(controller.playlists.single, track);
      });
      await harness.mount(tester, const Size(320, 800), scale: 2);
      await tester.tap(find.byTooltip('Descargas locales').last);
      await tester.pumpAndSettle();
      final deleteDownload = find.byTooltip('Eliminar archivo descargado');
      await tester.dragUntilVisible(
        deleteDownload,
        find.byType(ListView).first,
        const Offset(0, -300),
      );
      await tester.ensureVisible(deleteDownload);
      await tester.pumpAndSettle();
      await tester.tap(deleteDownload);
      await tester.pumpAndSettle();
      expect(find.text('Eliminar descarga'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(await tester.runAsync(file.exists), isTrue);
      expect(controller.downloads, hasLength(1));
      await tester.dragUntilVisible(
        deleteDownload,
        find.byType(ListView).first,
        const Offset(0, -300),
      );
      await tester.ensureVisible(deleteDownload);
      await tester.pumpAndSettle();
      await tester.tap(deleteDownload);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Eliminar archivo'));
      await tester.runAsync(() => tester.tap(find.text('Eliminar archivo')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => controller.removeDownload(job));
      await tester.pumpAndSettle();
      expect(controller.error, isNull);
      expect(await tester.runAsync(file.exists), isFalse);
      expect(controller.downloads, isEmpty);
      expect(controller.favoriteIds, contains('one'));
      expect(controller.playlists.single.trackIds, contains('one'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Biblioteca shows only Likes and user playlists with their own members',
    (tester) async {
      final controller = harness.controller;
      final extraTracks = List.generate(
        24,
        (index) => Track(
          id: 'catalog-$index',
          title: 'Catálogo $index',
          artist: 'Aurora',
          pageUrl: 'https://www.youtube.com/watch?v=catalog$index',
          duration: const Duration(minutes: 3),
        ),
      );
      controller.tracks.addAll(extraTracks);
      await tester.runAsync(() async {
        await controller.toggleFavorite(controller.tracks.first);
        await controller.createPlaylist('Mi lista');
        await controller.addToPlaylist(
          controller.playlists.single,
          controller.tracks[1],
        );
      });
      await harness.mount(tester, const Size(320, 800));
      await tester.tap(find.byIcon(Icons.library_music_outlined).last);
      await tester.pumpAndSettle();

      expect(find.text('Me gusta'), findsOneWidget);
      expect(find.text('Mi lista'), findsOneWidget);
      expect(find.text('Catálogo 0'), findsNothing);
      expect(find.text('Catálogo 23'), findsNothing);

      await tester.tap(find.text('Me gusta'));
      await tester.pumpAndSettle();
      expect(find.text(controller.tracks.first.title), findsOneWidget);
      expect(find.text(controller.tracks[1].title), findsNothing);
      expect(find.text('Catálogo 0'), findsNothing);

      await tester.tap(find.text('Todas las listas'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mi lista'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mi lista'));
      await tester.pumpAndSettle();
      expect(find.text(controller.tracks[1].title), findsOneWidget);
      expect(find.text(controller.tracks.first.title), findsNothing);
      expect(find.text('Catálogo 0'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Selected playlist header follows renames', (tester) async {
    final controller = harness.controller;
    await tester.runAsync(() => controller.createPlaylist('Nombre anterior'));
    final selected = controller.playlists.single;
    await tester.runAsync(
      () => controller.addToPlaylist(
        selected,
        const Track(
          id: 'playlist-track',
          title: 'Uno',
          artist: 'Artist',
          pageUrl: 'https://youtu.be/abcdefghijk',
        ),
      ),
    );
    await harness.mount(tester, const Size(320, 800), scale: 2);
    await tester.tap(find.byIcon(Icons.library_music_outlined).last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Nombre anterior'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nombre anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Descargar lista'), findsOneWidget);
    await tester.runAsync(
      () => controller.renamePlaylist(selected, 'Nombre actualizado'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nombre actualizado'), findsOneWidget);
    expect(find.text('Nombre anterior'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
