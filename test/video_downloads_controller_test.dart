import 'dart:io';

import 'package:aurora_music/features/downloads/application/video_downloads_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const _url = 'https://www.youtube.com/watch?v=abcdefghijk';

void main() {
  late Directory support;
  late VideoDownloadsController videos;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('aurora-videos-');
    videos = VideoDownloadsController(
      source: FakeSource(),
      supportDirectory: support,
    );
  });

  tearDown(() async {
    videos.dispose();
    // A started job may still be creating its folder.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await support.delete(recursive: true);
  });

  test('a rejected link keeps the reason and starts nothing', () {
    expect(videos.start('https://example.com/x'), isFalse);
    expect(videos.error, isNotNull);
    expect(videos.jobs, isEmpty);
    videos.clearError();
    expect(videos.error, isNull);
  });

  test('an accepted link is listed once while it downloads', () {
    var notified = 0;
    videos.addListener(() => notified++);
    expect(videos.start(_url), isTrue);
    expect(videos.jobs.single.url.toString(), contains('abcdefghijk'));
    expect(videos.start(_url), isFalse);
    expect(videos.error, 'Este video ya se está descargando.');
    expect(videos.jobs, hasLength(1));
    expect(notified, greaterThan(0));
  });
}
