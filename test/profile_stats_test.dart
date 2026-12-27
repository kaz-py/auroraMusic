import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ListenStats se serializa y rechaza datos corruptos', () {
    const s = ListenStats(
      totalListens: 5,
      recordings: [StatItem('A', 3, subtitle: 'X')],
      artists: [StatItem('X', 3)],
      recent: [RecentItem('A', 'X', at: 1)],
    );
    final back = ListenStats.fromJson(s.toJson())!;
    expect(back.totalListens, 5);
    expect(back.recent.single.at, 1);
    expect(ListenStats.fromJson({'t': 'x'}), isNull);
  });

  test(
    'profile uses authenticated v1 reads and a Unix range for charts and history',
    () async {
      final now = DateTime.utc(2026, 12, 26);
      final client = FmTrackerClient(
        transport: (r) async {
          expect(r.method, 'GET');
          expect(r.headers['Authorization'], 'Bearer example');
          if (r.uri.path.endsWith('/stats/summary')) {
            expect(r.uri.queryParameters, isEmpty);
            return const FmResponse(200, '{"plays":42}');
          }
          expect(
            r.uri.queryParameters['from'],
            '${now.subtract(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000}',
          );
          return switch (r.uri.path) {
            '/v1/users/ana/top/tracks' => const FmResponse(
              200,
              '{"items":[{"name":"Song","artist":"Group","plays":3}]}',
            ),
            '/v1/users/ana/top/artists' => const FmResponse(
              200,
              '{"items":[{"name":"Group","plays":4}]}',
            ),
            '/v1/users/ana/scrobbles' => const FmResponse(
              200,
              '{"scrobbles":[{"track":{"title":"Song"},"artist":{"name":"Group"},"listened_at":123}]}',
            ),
            _ => throw StateError('Unexpected request'),
          };
        },
      );
      final stats = await client.userStats(
        'ana',
        'example',
        StatsRange.week,
        now,
      );
      expect(stats.totalListens, 42);
      expect(stats.topTrack?.subtitle, 'Group');
      expect(stats.topArtist?.count, 4);
      expect(stats.recent.single.title, 'Song');
      expect(stats.recent.single.at, 123);
    },
  );
}
