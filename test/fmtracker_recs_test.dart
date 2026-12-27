import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/dj/application/fmtracker_recs.dart';
import 'package:aurora_music/features/sources/application/youtube_match.dart';
import 'package:flutter_test/flutter_test.dart';

const _similar =
    '{"status":"ready","items":[{"item":{"name":"Canción Uno","artist":"Banda Uno"}},{"item":{"name":"Canción Dos","artist":"Banda Dos"}}]}';

Track _yt(String title, String artist, int seconds) => Track(
  id: 'yt:${title.hashCode.toRadixString(36).padRight(11, 'x').substring(0, 11)}',
  title: title,
  artist: artist,
  duration: Duration(seconds: seconds),
  pageUrl: 'https://music.youtube.com/watch?v=x',
);

const _now = Track(id: 'n', title: 'Actual', artist: 'Banda Cero');
SessionContext get _ctx =>
    const SessionContext(participants: [], seed: 1, current: _now);

void main() {
  late List<Uri> calls;
  late Map<String, FmResponse> routes;
  late FmTrackerRecsSource src;
  var on = true;

  setUp(() {
    calls = [];
    routes = {'/v1/me/recommendations': const FmResponse(200, _similar)};
    on = true;
    src = FmTrackerRecsSource(
      readSession: () async => 'player',
      client: FmTrackerClient(
        transport: (r) async {
          calls.add(r.uri);
          expect(r.uri.queryParameters['kind'], 'tracks');
          expect(r.headers['Authorization'], 'Bearer player');
          final m = r.uri.path;
          return routes[m] ?? const FmResponse(404, '');
        },
      ),
      matcher: YoutubeMatcher(
        search: (q, k) async => [
          _yt('Canción Uno', 'Banda Uno', 200),
          _yt('Canción Dos', 'Banda Dos', 180),
        ],
        persist: false,
      ),
      enabled: () => on,
    );
  });

  test(
    'recomendaciones → candidatos de YouTube con prior bajo y cubo fmtracker',
    () async {
      final out = await src.fetch(_ctx, 6);
      expect(out, isNotEmpty);
      for (final c in out) {
        expect(c.bucket, RecBucket.fmtracker);
        expect(c.reason, 'Recomendado por FMTracker');
        expect(c.prior, inInclusiveRange(0.01, 0.4));
      }
      expect(src.source.bucket, RecBucket.fmtracker);
      expect(defaultRecMix[RecBucket.fmtracker]!, lessThan(0.15));
    },
  );

  test('insufficient history yields no candidates', () async {
    routes['/v1/me/recommendations'] = const FmResponse(
      200,
      '{"status":"not_enough_data","items":[]}',
    );
    expect(await src.fetch(_ctx, 6), isEmpty);
  });

  test('apagado: ninguna petición; fallos y 429: vacío y bloqueo', () async {
    on = false;
    expect(await src.fetch(_ctx, 6), isEmpty);
    expect(calls, isEmpty);
    on = true;
    routes['/v1/me/recommendations'] = const FmResponse(
      429,
      '{"error":{"code":"rate_limited"}}',
    );
    expect(await src.fetch(_ctx, 6), isEmpty);
    final n = calls.length;
    expect(await src.fetch(_ctx, 6), isEmpty);
    expect(calls.length, n);
  });

  test('artistas saltados no se ofrecen', () async {
    final out = await src.fetch(
      const SessionContext(
        participants: [],
        seed: 1,
        current: _now,
        skippedArtists: {'banda uno', 'banda dos'},
      ),
      6,
    );
    expect(out, isEmpty);
  });
}
