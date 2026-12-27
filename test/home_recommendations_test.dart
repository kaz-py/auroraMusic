import 'dart:async';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/home_recommendations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Track _song(String video, String artist) => Track(
  id: 'yt:$video',
  title: 'Tema $video',
  artist: artist,
  pageUrl: 'https://www.youtube.com/watch?v=$video',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final liked = _song('liked000001', 'Marea');
  final fresh = _song('fresh000001', 'Marea');
  final other = _song('fresh000002', 'Bruma');
  late AppController app;
  late FakeSource source;
  late List<String> asked;
  late DateTime now;
  HomeRecommendations? service;

  Future<void> start({bool withTaste = true}) async {
    source = FakeSource();
    app = await createTestController(tracks: [liked], source: source);
    if (withTaste) await app.toggleFavorite(app.tracks.first);
  }

  HomeRecommendations build(RelatedTracks? related) =>
      service = HomeRecommendations(app, related: related, now: () => now);

  setUp(() {
    asked = [];
    now = DateTime(2026, 12, 11, 12);
  });
  tearDown(() async {
    service?.dispose();
    service = null;
    await closeTestController(app);
  });

  test('asks the radio of liked songs and leaves out what is known', () async {
    await start();
    final s = build((id) async {
      asked.add(id);
      return [liked, fresh, other];
    });

    expect(s.attempted, isFalse);
    await s.ensureFresh();

    expect(asked, ['liked000001']);
    expect(s.items.map((t) => t.id), unorderedEquals([fresh.id, other.id]));
    expect(s.failed, isFalse);
  });

  test('keeps the result until it is old', () async {
    await start();
    final s = build((id) async {
      asked.add(id);
      return [fresh];
    });

    await s.ensureFresh();
    await s.ensureFresh();
    expect(asked, hasLength(1));

    now = now.add(const Duration(hours: 4));
    await s.ensureFresh();
    expect(asked, hasLength(2));
  });

  test('concurrent calls share one load', () async {
    await start();
    final answer = Completer<List<Track>>();
    final s = build((id) {
      asked.add(id);
      return answer.future;
    });

    final first = s.ensureFresh();
    await s.ensureFresh();
    expect(s.loading, isTrue);
    answer.complete([fresh]);
    await first;

    expect(asked, hasLength(1));
    expect(s.loading, isFalse);
  });

  test('a failure keeps the previous result and backs off', () async {
    await start();
    var offline = false;
    final s = build((id) async {
      asked.add(id);
      if (offline) throw StateError('offline');
      return [fresh];
    });
    await s.refresh();
    offline = true;
    await s.refresh();

    expect(s.failed, isTrue);
    expect(s.items.map((t) => t.id), [fresh.id]);
    await s.ensureFresh();
    expect(asked, hasLength(2));

    offline = false;
    now = now.add(const Duration(minutes: 6));
    await s.ensureFresh();
    expect(asked, hasLength(3));
    expect(s.failed, isFalse);
  });

  test('without radio it searches the strongest taste artist', () async {
    await start();
    source.searchMatches = [fresh];
    final s = build(null);

    await s.ensureFresh();

    expect(source.searchQueries, ['Marea songs']);
    expect(s.items.map((t) => t.id), [fresh.id]);
  });

  test('without any taste nothing is requested', () async {
    await start(withTaste: false);
    final s = build((id) async {
      asked.add(id);
      return [fresh];
    });

    await s.ensureFresh();

    expect(asked, isEmpty);
    expect(source.searchQueries, isEmpty);
    expect(s.attempted, isTrue);
    expect(s.items, isEmpty);

    // The first like makes it try again right away.
    await app.toggleFavorite(app.tracks.first);
    await s.ensureFresh();
    expect(s.items.map((t) => t.id), [fresh.id]);
  });

  test('a disliked song leaves the list without reloading', () async {
    await start();
    final s = build((id) async => [fresh, other]);
    await s.ensureFresh();

    await app.dislikeTrack(fresh);

    expect(s.items.map((t) => t.id), [other.id]);
  });
}
