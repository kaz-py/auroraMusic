import 'dart:io';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/fmtracker/application/listen.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_storage.dart';
import 'package:aurora_music/features/fmtracker/presentation/fmtracker_settings_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const sk = 'sessionkey1234567890abcdef';

class FakeTokenStore implements TokenStore {
  String? value;
  bool broken = false;
  @override
  Future<String?> read() async {
    if (broken) throw StateError('sin almacén');
    return value;
  }

  @override
  Future<void> write(String token) async {
    if (broken) throw StateError('sin almacén $token');
    value = token;
  }

  @override
  Future<void> delete() async => value = null;
}

Future<(FmTrackerService, FakeTokenStore)> _service({
  FmResponse response = const FmResponse(200, '{"username":"ana"}'),
  FmTransport? transport,
  bool broken = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = FakeTokenStore()..broken = broken;
  final service = FmTrackerService(
    preferences: await SharedPreferences.getInstance(),
    tokenStore: store,
    queueStore: MemoryListenQueueStore(),
    client: FmTrackerClient(transport: transport ?? (_) async => response),
  );
  await service.init();
  return (service, store);
}

void main() {
  group('FmTrackerService', () {
    test(
      'like retries a transient error but never unlikes a loved track',
      () async {
        var writes = 0;
        final (service, _) = await _service(
          transport: (r) async {
            if (r.uri.path == '/v1/me') {
              return const FmResponse(200, '{"username":"ana"}');
            }
            if (r.uri.path == '/v1/tracks') {
              return FmResponse(
                200,
                '{"id":12,"you":{"loved":${writes == 2}}}',
              );
            }
            expect(r.method, 'PUT');
            expect(r.uri.path, '/v1/me/loves/tracks/12');
            return FmResponse(++writes == 1 ? 503 : 204, '');
          },
        );
        addTearDown(service.dispose);
        await service.connect(sk);
        const track = Track(
          id: 'yt:abcdefghijk',
          title: 'Song',
          artist: 'Band',
        );
        await service.loveTrack(track);
        await service.loveTrack(track);
        expect(writes, 2);
      },
    );

    test(
      'playlist skips missing and duplicate songs in one temporary session',
      () async {
        final writes = <String>[];
        final (service, _) = await _service(
          transport: (r) async {
            if (r.method != 'GET') writes.add(r.uri.path);
            return switch (r.uri.path) {
              '/v1/me' => const FmResponse(200, '{"username":"ana"}'),
              '/v1/auth/login' => const FmResponse(
                200,
                '{"token":"temp","user":{"username":"ana"}}',
              ),
              '/v1/me/playlists' => const FmResponse(
                200,
                '{"items":[{"id":4,"title":"Trip","has":null}]}',
              ),
              '/v1/tracks' when r.uri.queryParameters['title'] == 'Missing' =>
                const FmResponse(404, ''),
              '/v1/tracks' => const FmResponse(200, '{"id":12}'),
              _ => const FmResponse(204, ''),
            };
          },
        );
        addTearDown(service.dispose);
        await service.connect(sk);
        const song = Track(id: 'yt:abcdefghijk', title: 'Song', artist: 'Band');
        final result = await service.addToPlaylist(
          null,
          'test-only',
          (lists) async => lists.single,
          tracks: const [
            Track(id: 'missing', title: 'Missing', artist: 'Band'),
            song,
            song,
          ],
        );
        expect(result, contains('1 sin coincidencia'));
        expect(writes, [
          '/v1/auth/login',
          '/v1/playlists/4/tracks/12',
          '/v1/auth/logout',
        ]);
      },
    );

    test(
      'library lookup rejects unknown or invalid songs without writes',
      () async {
        final calls = <FmRequest>[];
        var result = const FmResponse(404, '');
        final (service, _) = await _service(
          transport: (req) async {
            if (req.uri.path == '/v1/me') {
              return const FmResponse(200, '{"username":"ana"}');
            }
            calls.add(req);
            return result;
          },
        );
        addTearDown(service.dispose);
        const track = Track(
          id: 'yt:abcdefghijk',
          title: 'Song',
          artist: 'Band',
        );
        await expectLater(
          service.librarySong(track),
          throwsA(isA<FmTrackerException>()),
        );
        await service.connect(sk);
        await expectLater(
          service.librarySong(track),
          throwsA(
            isA<FmTrackerException>().having(
              (e) => e.message,
              'message',
              contains('catálogo'),
            ),
          ),
        );
        result = const FmResponse(200, '{"id":-1}');
        await expectLater(
          service.librarySong(track),
          throwsA(isA<FmTrackerException>()),
        );
        expect(calls.map((r) => r.method), ['GET', 'GET']);
        result = const FmResponse(200, '{"id":17,"you":{"loved":true}}');
        final song = await service.librarySong(track);
        expect(song.loved, isTrue);
        result = const FmResponse(204, '');
        await service.setLoved(song, false);
        expect(calls.last.method, 'DELETE');
        expect(calls.last.uri.path, '/v1/me/loves/tracks/17');
        await service.signOut();
        await expectLater(
          service.setLoved(song, true),
          throwsA(isA<FmTrackerException>()),
        );
        expect(calls, hasLength(4));
      },
    );

    test(
      'temporary playlist session closes on cancel, failure and account change',
      () async {
        final paths = <String>[];
        final (service, store) = await _service(
          transport: (req) async {
            paths.add(req.uri.path);
            return switch (req.uri.path) {
              '/v1/me' => const FmResponse(200, '{"username":"ana"}'),
              '/v1/auth/login' => const FmResponse(
                200,
                '{"token":"temp","user":{"username":"ana"}}',
              ),
              '/v1/me/playlists' => const FmResponse(
                200,
                '{"items":[{"id":4,"title":"Trip","has":false}]}',
              ),
              '/v1/auth/logout' => const FmResponse(204, ''),
              _ => const FmResponse(403, ''),
            };
          },
        );
        addTearDown(service.dispose);
        await service.connect(sk);
        const song = (id: 2, user: 'ana', loved: false);
        expect(
          await service.addToPlaylist(song, 'test-only', (_) async => null),
          isNull,
        );
        expect(paths.last, '/v1/auth/logout');
        expect(paths, isNot(contains('/v1/playlists/4/tracks/2')));
        await expectLater(
          service.addToPlaylist(
            song,
            'test-only',
            (lists) async => lists.single,
          ),
          throwsA(
            isA<FmTrackerException>().having((e) => e.status, 'status', 403),
          ),
        );
        expect(paths.last, '/v1/auth/logout');
        expect(store.value, sk);
        await expectLater(
          service.addToPlaylist(song, 'test-only', (lists) async {
            await service.signOut();
            return lists.single;
          }),
          throwsA(isA<FmTrackerException>()),
        );
        expect(
          paths.where((p) => p == '/v1/playlists/4/tracks/2'),
          hasLength(1),
        );
        expect(paths.where((p) => p == '/v1/auth/logout'), hasLength(3));
        expect(store.value, isNull);
      },
    );

    testWidgets('device code links a private profile and revokes on logout', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final store = FakeTokenStore();
      final paths = <String>[];
      final service = FmTrackerService(
        preferences: await SharedPreferences.getInstance(),
        tokenStore: store,
        queueStore: MemoryListenQueueStore(),
        client: FmTrackerClient(
          transport: (r) async {
            paths.add(r.uri.path);
            return switch (r.uri.path) {
              '/oauth/device_authorization' => const FmResponse(
                200,
                '{"user_code":"LINK","device_code":"private",'
                '"verification_uri":"https://fm.elisiei.cc/oauth/device",'
                '"expires_in":600,"interval":5}',
              ),
              '/oauth/token' => const FmResponse(
                200,
                '{"access_token":"$sk","token_type":"Bearer",'
                '"scope":"scrobble read:private"}',
              ),
              '/v1/me' => const FmResponse(200, '{"username":"ana"}'),
              '/oauth/revoke' => const FmResponse(200, '{}'),
              _ => throw StateError('Unexpected request'),
            };
          },
        ),
      );
      addTearDown(service.dispose);
      await service.init();
      final first = service.connect('app', device: true);
      await tester.pump();
      expect(service.deviceCode, 'LINK');
      service.cancelAuthorization();
      await tester.pump(const Duration(seconds: 5));
      await first;
      expect(store.value, isNull);
      expect(paths, ['/oauth/device_authorization']);

      final second = service.connect('app', device: true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      await second;
      expect(store.value, sk);
      expect(service.deviceCode, isNull);
      expect(service.authorized, isTrue);
      expect(service.canRecommend, isFalse);
      await service.setEnabled(true);
      expect(service.canRecommend, isTrue);
      await service.signOut();
      expect(paths.last, '/oauth/revoke');
      expect(store.value, isNull);
      expect(service.canRecommend, isFalse);
    });

    test('desactivado por defecto y sin sesión', () async {
      final (s, store) = await _service();
      expect(s.enabled, isFalse);
      expect(s.active, isFalse);
      expect(store.value, isNull);
    });

    test('conectar guarda solo la sesión; encender activa', () async {
      final (s, store) = await _service();
      await s.connect(' $sk ');
      expect(store.value, sk);
      expect(s.username, 'ana');
      expect(s.message, isNot(contains(sk)));
      expect(s.enabled, isFalse);
      expect(s.needsEnable, isTrue);
      await s.setEnabled(true);
      expect(s.active, isTrue);
      expect(s.scrobbler.enabled, isTrue);
    });

    test('credenciales incorrectas: no se guarda nada', () async {
      final (s, store) = await _service(
        response: const FmResponse(401, '{"error":{"code":"unauthorized"}}'),
      );
      await s.connect(sk);
      expect(store.value, isNull);
      expect(s.status, FmStatus.invalid);
      expect(s.message, isNot(contains(sk)));
    });

    test('sin almacenamiento seguro no se guarda', () async {
      final (s, store) = await _service(broken: true);
      expect(s.secureUnavailable, isTrue);
      await s.connect(sk);
      expect(store.value, isNull);
      await s.setEnabled(true);
      expect(s.enabled, isFalse);
    });

    test('desconectar borra sesión, usuario, interruptor y cola', () async {
      final (s, store) = await _service();
      await s.connect(sk);
      await s.setEnabled(true);
      await s.signOut();
      expect(store.value, isNull);
      expect(s.username, isNull);
      expect(s.enabled, isFalse);
      expect(s.pending, 0);
    });

    test(
      'HTTP 401 al enviar desconecta la sesión y conserva la cola',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = FakeTokenStore();
        final queue = MemoryListenQueueStore()
          ..saved = [
            const Listen(artist: 'A', title: 'T', listenedAt: 1700000000),
          ];
        final s = FmTrackerService(
          preferences: await SharedPreferences.getInstance(),
          tokenStore: store,
          queueStore: queue,
          client: FmTrackerClient(
            transport: (r) async => r.uri.path == '/v1/me'
                ? const FmResponse(200, '{"username":"ana"}')
                : const FmResponse(401, '{"error":{"code":"unauthorized"}}'),
          ),
        );
        await s.init();
        await s.connect(sk);
        await s.setEnabled(true);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(s.hasSession, isFalse);
        expect(store.value, isNull);
        expect(s.status, FmStatus.invalid);
        expect(s.pending, 1);
      },
    );
  });

  group('limpieza de restos anteriores', () {
    test('borra solo las claves del servicio anterior', () async {
      final removed = <String>[];
      await removeLegacyScrobbleData(Directory.systemTemp.createTempSync(), [
        'listenbrainz.enabled',
        'listenbrainz.user',
        'lastfm.enabled',
        'lastfm.stats.ana.all',
        'fmtracker.enabled',
        'otra.cosa',
      ], (k) async => removed.add(k));
      expect(removed, [
        'listenbrainz.enabled',
        'listenbrainz.user',
        'lastfm.enabled',
        'lastfm.stats.ana.all',
      ]);
    });
  });

  group('FmTrackerSettingsPanel', () {
    Future<void> pump(
      WidgetTester tester,
      FmTrackerService s,
      Size size,
      double scale,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: FmTrackerSettingsPanel(service: s),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('the panel updates on failure and on the next track', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        FmTrackerService.enabledKey: true,
        FmTrackerService.userKey: 'ana',
      });
      var now = DateTime.utc(2026);
      final service = FmTrackerService(
        preferences: await SharedPreferences.getInstance(),
        tokenStore: FakeTokenStore()..value = sk,
        queueStore: MemoryListenQueueStore(),
        clock: () => now,
        client: FmTrackerClient(
          transport: (_) async => const FmResponse(204, ''),
        ),
      );
      addTearDown(service.dispose);
      await service.init();
      await pump(tester, service, const Size(500, 900), 1);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      const invalid = Track(
        id: 'a',
        title: 'Missing',
        artist: 'Unknown Artist',
      );
      for (final second in [0, 15, 30]) {
        service.observe(
          invalid,
          playing: true,
          position: Duration(seconds: second),
          duration: const Duration(minutes: 1),
        );
        await tester.pump();
        now = now.add(const Duration(seconds: 15));
      }
      expect(
        find.textContaining('No se pudo publicar «Missing»'),
        findsOneWidget,
      );
      service.observe(
        const Track(id: 'b', title: 'Tarantino', artist: 'LISA'),
        playing: true,
        position: Duration.zero,
        duration: const Duration(seconds: 172),
      );
      await tester.pump();
      expect(find.textContaining('Tarantino — LISA'), findsOneWidget);
      expect(find.textContaining('86 s escuchados'), findsOneWidget);
      expect(find.textContaining('Último error'), findsNothing);
      expect(find.textContaining('Missing'), findsNothing);
    });

    testWidgets('formulario, conectar, estado y desconectar', (tester) async {
      final (s, store) = (await tester.runAsync(_service))!;
      await pump(tester, s, const Size(500, 900), 1);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isTrue,
      );
      await tester.enterText(find.byType(TextField), sk);
      await tester.tap(find.text('Conectar'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(store.value, sk);
      expect(find.textContaining('ana'), findsWidgets);
      expect(find.textContaining(sk), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(find.textContaining('Desconectar'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(store.value, isNull);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('switching to device authorization clears the private token', (
      tester,
    ) async {
      final (s, _) = (await tester.runAsync(_service))!;
      await pump(tester, s, const Size(500, 900), 1);
      await tester.enterText(find.byType(TextField), sk);
      await tester.tap(find.text('Usar OAuth con código'));
      await tester.pump();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
      expect(find.text('Obtener código'), findsOneWidget);
    });

    for (final size in const [Size(320, 640), Size(1400, 900)]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('sin desbordes a ${size.width.toInt()} px, texto x$scale', (
          tester,
        ) async {
          final (s, _) = (await tester.runAsync(_service))!;
          await pump(tester, s, size, scale);
          expect(tester.takeException(), isNull);
          await tester.runAsync(() => s.connect(sk));
          await tester.pump();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
