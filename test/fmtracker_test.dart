import 'dart:async';
import 'dart:convert';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_storage.dart';
import 'package:aurora_music/features/fmtracker/application/listen.dart';
import 'package:aurora_music/features/fmtracker/application/scrobbler.dart';
import 'package:flutter_test/flutter_test.dart';

const sk = 'sessionkey1234567890abcdef';

const song = Track(
  id: 'yt:aaaaaaaaaaa',
  title: 'Song One (Official Video)',
  artist: 'Some Band - Topic',
  album: 'The Album',
  duration: Duration(minutes: 3),
);
const other = Track(
  id: 'yt:bbbbbbbbbbb',
  title: 'Song Two',
  artist: 'Other Artist',
  duration: Duration(minutes: 3),
);

/// Transporte falso: guarda las peticiones y responde con [script].
class FakeNet {
  final requests = <FmRequest>[];
  final script = <FmResponse>[];
  FmResponse? fallback;
  Future<FmResponse> call(FmRequest r) async {
    requests.add(r);
    if (script.isNotEmpty) return script.removeAt(0);
    if (fallback != null) return fallback!;
    if (r.uri.path == '/v1/now-playing') return const FmResponse(204, '');
    final items = jsonDecode(r.body!)['scrobbles'] as List;
    return FmResponse(
      200,
      jsonEncode({'results': List.filled(items.length, 'accepted')}),
    );
  }

  List<Map<String, dynamic>> method(String path) => [
    for (final r in requests)
      if (r.uri.path == path && r.body != null)
        jsonDecode(r.body!) as Map<String, dynamic>,
  ];
}

FmTrackerClient clientOf(FakeNet net) => FmTrackerClient(transport: net.call);

class Rig {
  Rig({FmTransport? transport}) {
    scrobbler = Scrobbler(
      client: FmTrackerClient(transport: transport ?? net.call),
      store: store,
      readSession: () async => sk,
      clock: () => now,
      delay: (_) async {},
      scheduleRetry: (d, f) => retries.add(d),
    )..enabled = true;
  }
  final net = FakeNet();
  final store = MemoryListenQueueStore();
  final retries = <Duration>[];
  var now = DateTime.utc(2026, 10, 24, 12);
  late final Scrobbler scrobbler;

  Future<void> play(Track track, int seconds, {int from = 0}) async {
    for (var i = 0; i <= seconds; i++) {
      scrobbler.observe(
        track,
        playing: true,
        position: Duration(seconds: from + i),
        duration: track.duration,
      );
      now = now.add(const Duration(seconds: 1));
    }
    await pumpEventQueue();
  }
}

void main() {
  test('validates a player token over HTTPS, never in the URL', () async {
    final net = FakeNet()
      ..script.add(const FmResponse(200, '{"username":"ana"}'));
    expect(await clientOf(net).username(sk), 'ana');
    final req = net.requests.single;
    expect(req.uri.toString(), 'https://api.femme.elisiei.cc/v1/me');
    expect(req.headers['Authorization'], 'Bearer $sk');
    expect(req.body, isNull);
  });

  test('device authorization respects pending, slow_down and revocation', () async {
    final net = FakeNet()
      ..script.addAll([
        const FmResponse(
          200,
          '{"user_code":"USER","device_code":"DEVICE","verification_uri":"https://fm.elisiei.cc/oauth/device","interval":5,"expires_in":600}',
        ),
        const FmResponse(400, '{"error":"authorization_pending"}'),
        const FmResponse(400, '{"error":"slow_down"}'),
        const FmResponse(
          200,
          '{"access_token":"access","token_type":"Bearer","scope":"scrobble read:private"}',
        ),
        const FmResponse(200, '[]'),
      ]);
    final client = clientOf(net);
    final grant = await client.authorize('app');
    expect(grant.userCode, 'USER');
    final waits = <int>[];
    final token = await client.waitForToken(
      'app',
      grant,
      () => false,
      delay: (d) async => waits.add(d.inSeconds),
    );
    expect(waits, [5, 5, 10]);
    expect(token, 'access');
    expect(
      Uri.splitQueryString(net.requests.first.body!)['scope'],
      'scrobble read:private',
    );
    expect(
      Uri.splitQueryString(net.requests[1].body!)['device_code'],
      'DEVICE',
    );
    await client.revoke(token!);
    expect(net.requests.last.uri.path, '/oauth/revoke');
    expect(net.requests.last.body, 'token=access');
  });

  test('cancelled authorization does not poll or store a session', () async {
    final net = FakeNet();
    const grant = DeviceGrant(
      'd',
      'u',
      Duration(minutes: 1),
      Duration(seconds: 5),
    );
    expect(
      await clientOf(
        net,
      ).waitForToken('app', grant, () => true, delay: (_) async {}),
      isNull,
    );
    expect(net.requests, isEmpty);
  });

  test('errors never include tokens, even if the server echoes them', () async {
    final net = FakeNet()
      ..fallback = const FmResponse(401, '{"error":{"message":"$sk"}}');
    await expectLater(
      clientOf(net).username(sk),
      throwsA(
        isA<FmTrackerException>().having(
          (e) => e.message,
          'message',
          isNot(contains(sk)),
        ),
      ),
    );
    final result = await FmTrackerClient(
      transport: (r) async => throw Exception(r.headers),
    ).scrobble(sk, [const Listen(artist: 'A', title: 'T', listenedAt: 1)]);
    expect(result.status, FmSubmitStatus.retry);
    expect(result.detail, isNot(contains(sk)));
  });

  test(
    'counts accepted plays only and retries incomplete confirmations',
    () async {
      final net = FakeNet()
        ..script.addAll([
          const FmResponse(
            200,
            '{"results":["accepted","duplicate","too_old"]}',
          ),
          const FmResponse(200, '{"results":[]}'),
        ]);
      final batch = List.generate(
        3,
        (i) => Listen(artist: 'A', title: 'T$i', listenedAt: i + 1),
      );
      final r = await clientOf(net).scrobble(sk, batch);
      expect(r.status, FmSubmitStatus.ok);
      expect(r.accepted, 1);
      expect(r.detail, contains('1'));
      expect(
        (await clientOf(net).scrobble(sk, batch)).status,
        FmSubmitStatus.retry,
      );
    },
  );

  group('umbral', () {
    test('min(50 %, 4 min) con mínimo 30 s', () {
      expect(
        scrobbleThreshold(const Duration(minutes: 3)),
        const Duration(seconds: 90),
      );
      expect(
        scrobbleThreshold(const Duration(minutes: 20)),
        const Duration(minutes: 4),
      );
      expect(
        scrobbleThreshold(const Duration(seconds: 40)),
        const Duration(seconds: 30),
      );
      expect(scrobbleThreshold(const Duration(seconds: 29)), isNull);
      expect(scrobbleThreshold(Duration.zero), const Duration(minutes: 4));
    });

    test('no cuenta antes del umbral y cuenta justo al llegar', () async {
      final rig = Rig();
      await rig.play(song, 80);
      expect(rig.net.method('/v1/scrobbles'), isEmpty);
      await rig.play(song, 15, from: 81);
      expect(rig.net.method('/v1/scrobbles'), hasLength(1));
    });

    test('saltar hacia delante no suma tiempo', () async {
      final rig = Rig();
      await rig.play(song, 5);
      rig.scrobbler.observe(
        song,
        playing: true,
        position: const Duration(seconds: 170),
        duration: song.duration,
      );
      await pumpEventQueue();
      expect(rig.net.method('/v1/scrobbles'), isEmpty);
    });

    test('desactivado no envía nada y pistas cortas no cuentan', () async {
      final rig = Rig()..scrobbler.enabled = false;
      await rig.play(song, 120);
      expect(rig.net.requests, isEmpty);
      rig.scrobbler.enabled = true;
      const short = Track(
        id: 'x',
        title: 'Corta',
        artist: 'Alguien',
        duration: Duration(seconds: 25),
      );
      await rig.play(short, 25);
      expect(rig.net.method('/v1/scrobbles'), isEmpty);
    });
  });

  group('deduplicación y parámetros', () {
    test(
      'Japanese metadata reaches now-playing and scrobbles intact',
      () async {
        final rig = Rig();
        const track = Track(
          id: 'jp',
          title: '百花繚乱 [Official Audio]',
          artist: '幾田りら - Topic',
          duration: Duration(minutes: 3),
        );
        await rig.play(track, 90);
        expect(rig.net.method('/v1/now-playing').single['title'], '百花繚乱');
        final item = rig.net.method('/v1/scrobbles').single['scrobbles'].single;
        expect(item['title'], '百花繚乱');
        expect(item['artist'], '幾田りら');
        expect(rig.scrobbler.sentCount, 1);
        expect(rig.scrobbler.lastError, isNull);
        expect(listenTitleKey('百花繚乱'), isNot(listenTitleKey('夜に駆ける')));
        expect(listenTitle('…!?'), isNull);
      },
    );

    test('a rejected older listen does not label the accepted song', () async {
      final rig = Rig();
      rig.net.fallback = const FmResponse(503, '');
      await rig.play(song, 90);
      expect(rig.scrobbler.lastError, isNotNull);
      await rig.play(other, 0);
      expect(rig.scrobbler.lastError, isNull);
      rig.net.script.addAll([
        const FmResponse(204, ''),
        const FmResponse(200, '{"results":["too_old","accepted"]}'),
      ]);
      await rig.play(other, 90);
      expect(rig.scrobbler.sentCount, 1);
      expect(rig.scrobbler.pending, 0);
      expect(rig.scrobbler.lastError, isNull);
    });

    test('late failure stays queued without marking the next track', () async {
      final response = Completer<FmResponse>();
      final rig = Rig(
        transport: (request) async => request.method == 'POST'
            ? response.future
            : const FmResponse(204, ''),
      );
      await rig.play(song, 90);
      await rig.play(other, 1);
      response.complete(const FmResponse(503, ''));
      await pumpEventQueue();
      expect(rig.scrobbler.tracking, other);
      expect(rig.scrobbler.lastError, isNull);
      expect(rig.scrobbler.pending, 1);
      expect(rig.retries, isNotEmpty);
    });

    test('una sesión se cuenta una vez; repetir cuenta otra', () async {
      final rig = Rig();
      await rig.play(song, 170);
      expect(rig.net.method('/v1/scrobbles'), hasLength(1));
      await rig.play(song, 100);
      expect(rig.net.method('/v1/scrobbles'), hasLength(2));
    });

    test(
      'scrobble: campos, marca de tiempo y sesión, sin contraseña',
      () async {
        final rig = Rig();
        final start = rig.now;
        await rig.play(song, 100);
        final f =
            rig.net.method('/v1/scrobbles').single['scrobbles'].single as Map;
        expect(f['artist'], 'Some Band');
        expect(f['title'], 'Song One');
        expect(f['album'], 'The Album');
        expect(f['duration_ms'], 180000);
        expect(f['listened_at'], start.millisecondsSinceEpoch ~/ 1000);
        expect(rig.net.requests.last.headers['Authorization'], 'Bearer $sk');
        expect(rig.net.requests.last.method, 'POST');
        expect(jsonEncode(f), isNot(contains(sk)));
        expect(f.containsKey('password'), isFalse);
        expect(
          rig.store.saved.map((l) => jsonEncode(l.toJson())).join(),
          isNot(contains(sk)),
        );
      },
    );

    test('updateNowPlaying sin marca de tiempo y una vez por pista', () async {
      final rig = Rig();
      await rig.play(song, 20);
      final nows = rig.net.method('/v1/now-playing');
      expect(nows, hasLength(1));
      expect(nows.single.containsKey('listened_at'), isFalse);
      expect(nows.single['artist'], 'Some Band');
      expect(rig.net.requests.single.method, 'PUT');
      rig.scrobbler.observe(
        null,
        playing: false,
        position: Duration.zero,
        duration: Duration.zero,
      );
      await pumpEventQueue();
      expect(rig.net.requests.last.method, 'DELETE');
    });

    test('normaliza ruido de YouTube', () {
      expect(listenTitle('Canción [Official Audio]'), 'Canción');
      expect(listenTitle('Song (Remastered 2011)'), 'Song (Remastered 2011)');
      expect(listenTitle('(Official Video)'), isNull);
      expect(listenArtist('Band - Topic'), 'Band');
      expect(listenArtist('Unknown Artist'), isNull);
    });
  });

  group('cola, reintentos y límite', () {
    test(
      'sin red: se encola, persiste y se reintenta con espera creciente',
      () async {
        final rig = Rig();
        rig.net.fallback = const FmResponse(503, '');
        await rig.play(song, 100);
        expect(rig.scrobbler.pending, 1);
        expect(rig.store.saved, hasLength(1));
        expect(rig.retries.single, const Duration(seconds: 30));
        await rig.scrobbler.flush();
        expect(rig.retries.last, const Duration(seconds: 60));
      },
    );

    test('al volver la red se envía todo en un lote', () async {
      final rig = Rig();
      rig.net.fallback = const FmResponse(503, '');
      await rig.play(song, 100);
      await rig.play(other, 100);
      expect(rig.scrobbler.pending, 2);
      rig.net.fallback = null;
      await rig.scrobbler.flush();
      final batch = rig.net.method('/v1/scrobbles').last;
      expect(batch['scrobbles'], hasLength(2));
      expect(rig.scrobbler.pending, 0);
      expect(rig.store.saved, isEmpty);
    });

    test('HTTP 429 respeta el bloqueo y no reenvía antes', () async {
      final rig = Rig();
      rig.net.script.addAll([
        const FmResponse(200, '{}'), // updateNowPlaying
        const FmResponse(429, '{}', {'retry-after': '42'}),
      ]);
      await rig.play(song, 100);
      expect(rig.scrobbler.pending, 1);
      expect(rig.retries.last, const Duration(seconds: 43));
      final before = rig.net.requests.length;
      await rig.scrobbler.flush();
      expect(rig.net.requests.length, before);
      rig.now = rig.now.add(const Duration(seconds: 45));
      await rig.scrobbler.flush();
      expect(rig.scrobbler.pending, 0);
    });

    test('HTTP 401 detiene el envío y conserva la cola', () async {
      final rig = Rig();
      rig.net.script.addAll([
        const FmResponse(200, '{}'),
        const FmResponse(401, '{}'),
      ]);
      await rig.play(song, 100);
      expect(rig.scrobbler.authFailed, isTrue);
      expect(rig.scrobbler.pending, 1);
    });

    test('lote rechazado se parte; el malo se descarta', () async {
      final rig = Rig();
      rig.net.fallback = const FmResponse(503, '');
      await rig.play(song, 100);
      await rig.play(other, 100);
      rig.net.script.addAll([
        const FmResponse(400, '{}'),
        const FmResponse(400, '{}'),
      ]);
      rig.net.fallback = null;
      await rig.scrobbler.flush();
      expect(rig.scrobbler.pending, 0);
    });

    test('la cola está acotada', () async {
      final store = MemoryListenQueueStore();
      final net = FakeNet()..fallback = const FmResponse(503, '');
      var now = DateTime.utc(2026);
      final s = Scrobbler(
        client: clientOf(net),
        store: store,
        readSession: () async => sk,
        clock: () => now,
        scheduleRetry: (_, _) {},
        maxQueue: 3,
      )..enabled = true;
      for (var i = 0; i < 6; i++) {
        final t = Track(
          id: 't$i',
          title: 'Tema $i',
          artist: 'Artista $i',
          duration: const Duration(minutes: 1),
        );
        for (var k = 0; k <= 40; k++) {
          s.observe(
            t,
            playing: true,
            position: Duration(seconds: k),
            duration: t.duration,
          );
          now = now.add(const Duration(seconds: 1));
        }
        await pumpEventQueue();
      }
      expect(s.pending, 3);
      expect(store.saved.first.title, 'Tema 3');
    });
  });
}
