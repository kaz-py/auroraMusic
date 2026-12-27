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
  bool broken = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = FakeTokenStore()..broken = broken;
  final service = FmTrackerService(
    preferences: await SharedPreferences.getInstance(),
    tokenStore: store,
    queueStore: MemoryListenQueueStore(),
    client: FmTrackerClient(transport: (_) async => response),
  );
  await service.init();
  return (service, store);
}

void main() {
  group('FmTrackerService', () {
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
