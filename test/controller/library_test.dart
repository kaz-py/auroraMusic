import 'dart:async';
import 'dart:io';

import 'package:aurora_music/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/controller_harness.dart';

void main() {
  test(
    'favorites and playlist ordering are persisted, stale playlist edits merge',
    () async {
      final controller = await createTestController();
      addTearDown(() => closeTestController(controller));
      await controller.toggleFavorite(first);
      await controller.createPlaylist('Viaje');
      final stale = controller.playlists.single;
      await controller.addToPlaylist(stale, first);
      await controller.addToPlaylist(stale, second);
      await controller.reorderPlaylist(stale, 0, 2);
      expect((await controller.database.readPlaylists()).single.trackIds, [
        'two',
        'one',
      ]);
      expect(await controller.database.readFavorites(), {'one'});
    },
  );

  test(
    'concurrent playlist additions and stale rename preserve every item',
    () async {
      final controller = await createTestController();
      addTearDown(() => closeTestController(controller));
      await controller.createPlaylist('Primera');
      final stale = controller.playlists.single;
      await Future.wait([
        controller.addToPlaylist(stale, first),
        controller.addToPlaylist(stale, second),
        controller.addToPlaylist(stale, third),
      ]);
      await controller.renamePlaylist(stale, 'Final');
      final saved = (await controller.database.readPlaylists()).single;
      expect(saved.name, 'Final');
      expect(saved.trackIds.toSet(), {'one', 'two', 'three'});
    },
  );

  test(
    'playlist download skips local files and duplicates, cancels and retries',
    () async {
      final source = FakeSource()..downloadGate = Completer<void>();
      final c = await createTestController(
        source: source,
        tracks: [first, second],
      );
      addTearDown(() => closeTestController(c));
      final local = Track(
        id: 'local',
        title: 'Local',
        artist: 'Artist',
        localPath: '${c.supportDirectory.path}/local.mp3',
      );
      await File(local.localPath!).writeAsBytes([1]);
      final tracks = [first, local, first, second];
      await c.downloadPlaylist('list', tracks);
      while (source.activeDownloads == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(c.downloads.map((j) => j.track.id), ['two', 'one']);
      expect(c.downloads.first.status, DownloadStatus.queued);
      expect(c.downloads.last.status, DownloadStatus.downloading);
      await c.cancelPlaylistDownload('list');
      expect(
        c.downloads.every((j) => j.status == DownloadStatus.cancelled),
        isTrue,
      );
      source.downloadGate!.complete();
      await c.downloadPlaylist('list', tracks);
      while (c.downloads.any((j) => j.isActive)) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(source.maxActiveDownloads, 1);
      expect(
        c.downloads.where((j) => j.status == DownloadStatus.completed),
        hasLength(2),
      );
      await c.downloadPlaylist('list', tracks);
      expect(c.downloads, hasLength(4));
      expect(await File(local.localPath!).readAsBytes(), [1]);
    },
  );

  test(
    'downloads run serially and become playable local library files',
    () async {
      final source = FakeSource()..downloadGate = Completer<void>();
      final controller = await createTestController(source: source);
      addTearDown(() => closeTestController(controller));
      await controller.downloadTrack(first);
      await controller.downloadTrack(second);
      while (source.activeDownloads == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      source.downloadGate!.complete();
      while (controller.downloads.any(
        (job) =>
            job.status == DownloadStatus.queued ||
            job.status == DownloadStatus.downloading,
      )) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(source.maxActiveDownloads, 1);
      expect(
        controller.tracks.every((track) => track.localPath != null),
        isTrue,
      );
      await controller.playTrack(controller.tracks.first);
      expect(source.resolved, isEmpty);
    },
  );

  test(
    'stale favorites preserve offline files and deletion retains library metadata',
    () async {
      final controller = await createTestController();
      addTearDown(() => closeTestController(controller));
      await controller.downloadTrack(first);
      while (controller.downloads.single.status != DownloadStatus.completed) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final file = File(controller.tracks.single.localPath!);
      await controller.toggleFavorite(first);
      expect(controller.tracks.single.localPath, file.path);
      await controller.createPlaylist('Offline');
      await controller.addToPlaylist(controller.playlists.single, first);
      await controller.removeDownload(controller.downloads.single);
      expect(await file.exists(), isFalse);
      expect(controller.tracks.single.localPath, isNull);
      expect(controller.downloads, isEmpty);
      expect(await controller.database.readDownloads(), isEmpty);
      expect(await controller.database.readFavorites(), {'one'});
      expect(controller.playlists.single.trackIds, ['one']);
    },
  );

  test(
    'Windows download deletion accepts equivalent drive casing',
    () async {
      final controller = await createTestController();
      addTearDown(() => closeTestController(controller));
      await controller.downloadTrack(first);
      while (controller.downloads.single.status != DownloadStatus.completed) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final job = controller.downloads.single;
      final original = File(job.localPath!);
      final path = original.absolute.path;
      expect(path[1], ':');
      final drive = path[0] == path[0].toUpperCase()
          ? path[0].toLowerCase()
          : path[0].toUpperCase();
      job.localPath = '$drive${path.substring(1)}';
      await controller.removeDownload(job);
      expect(controller.error, isNull);
      expect(await original.exists(), isFalse);
      expect(controller.downloads, isEmpty);
    },
    skip: !Platform.isWindows,
  );

  test('download deletion rejects files outside app storage', () async {
    final controller = await createTestController();
    addTearDown(() => closeTestController(controller));
    final directory = Directory(
      '${controller.supportDirectory.path}/downloads',
    );
    await directory.create();
    final outside = File('${controller.supportDirectory.path}/keep.mp3');
    await outside.writeAsBytes([1, 2, 3]);
    final job = DownloadJob(id: 'outside', track: first)
      ..status = DownloadStatus.completed
      ..localPath = outside.path;
    controller.downloads.add(job);
    await controller.removeDownload(job);
    expect(await outside.exists(), isTrue);
    expect(controller.downloads, contains(job));
    expect(controller.error, contains('fuera'));
  });

  test(
    'download jobs retain their destination root and never overwrite files',
    () async {
      final controller = await createTestController();
      addTearDown(() => closeTestController(controller));
      await controller.downloadTrack(first);
      while (controller.downloads.single.status != DownloadStatus.completed) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final job = controller.downloads.single;
      final original = File(job.localPath!);
      expect(
        job.destinationRoot,
        await Directory(original.parent.path).resolveSymbolicLinks(),
      );
      await controller.preferences.setString(
        'downloadsDirectory',
        '${controller.supportDirectory.path}/another-folder',
      );
      await controller.removeDownload(job);
      expect(await original.exists(), isFalse);
    },
  );

  test(
    'shutdown waits for an active download before closing its database',
    () async {
      final source = FakeSource()..downloadGate = Completer<void>();
      final controller = await createTestController(source: source);
      await controller.downloadTrack(first);
      while (source.activeDownloads == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      controller.dispose();
      source.downloadGate!.complete();
      await controller.closed;
      await controller.supportDirectory.delete(recursive: true);
      expect(source.activeDownloads, 0);
    },
  );
}
