import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/account/presentation/profile_page.dart';
import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:aurora_music/features/account/presentation/avatar_image.dart';
import 'package:aurora_music/features/account/presentation/profile_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';
import 'support/cloud_fakes.dart';
import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/application/account_wiring.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/library_snapshot_store.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/account/presentation/listen_claim.dart';

Future<Uint8List> _png(int w, int h) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const Color(0xFFCC3355),
  );
  final image = await recorder.endRecording().toImage(w, h);
  return (await image.toByteData(
    format: ui.ImageByteFormat.png,
  ))!.buffer.asUint8List();
}

void main() {
  for (final choice in ['accept', 'reject', 'dismiss', 'switch']) {
    testWidgets('anonymous listening consent: $choice', (tester) async {
      final c = await tester.runAsync(createTestController) as AppController;
      addTearDown(c.dispose);
      final auth = FakeAuthService(
        identity: const CloudIdentity(id: 'one', username: 'TestUser'),
      );
      final accounts = AccountService(
        config: const CloudConfig(
          cloudUrl: 'https://aurora.test',
          discordClientId: '1234567890',
        ),
        auth: auth,
        http: FakeCloudHttp()
          ..handler = (_) async => const CloudHttpResponse(200, '{}'),
      );
      c.accounts = accounts;
      bindAccountProfile(c, accounts);
      await c.database.recordListen(
        const Track(
          id: 'local_a',
          title: 'Local',
          artist: 'Test',
          localPath: '/private',
        ),
        '',
        'd',
      );
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final dialog = ListenClaim(tester.element(find.byType(Scaffold)), c);
      addTearDown(dialog.dispose);
      await accounts.init();
      await tester.pumpAndSettle();
      expect(find.textContaining('TestUser'), findsOneWidget);
      final store = LibrarySnapshotStore(
        database: c.database,
        preferences: c.preferences,
      );
      expect(
        (await store.read('one')).items.keys,
        isNot(contains('history:local_a')),
      );
      if (choice == 'switch') {
        auth.identity = const CloudIdentity(id: 'two', username: 'Other');
        auth.notify();
        await tester.pump();
      }
      if (choice == 'dismiss') {
        await tester.tapAt(const Offset(1, 1));
      } else {
        await tester.tap(
          find.text(
            choice == 'reject' ? 'Mantener en este dispositivo' : 'Incorporar',
          ),
        );
      }
      await tester.pumpAndSettle();
      final accept = choice == 'accept';
      expect(c.database.engine.anonymousPlays().toInt(), accept ? 0 : 1);
      expect(
        await c.database.readListens('one', top: true),
        hasLength(accept ? 1 : 0),
      );
      expect(await c.database.readListens('two', top: true), isEmpty);
      expect(
        (await store.read('one')).items.containsKey('history:local_a'),
        accept,
      );
      expect(c.listenClaim.value, isNull);
    });
  }
  testWidgets('profile opens repeated listens, ranking and returns', (
    tester,
  ) async {
    final c = await tester.runAsync(createTestController) as AppController;
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProfilePage(controller: c)),
      ),
    );
    await tester.tap(find.text('Historial de reproducción'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no hay escuchas registradas'), findsOneWidget);
    for (final id in ['A', 'B', 'A']) {
      await c.database.recordListen(
        Track(id: id, title: id, artist: 'Artist'),
        '',
        'device',
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('A'), findsNWidgets(2));
    await tester.tap(find.text('Más escuchadas'));
    await tester.pumpAndSettle();
    expect(find.text('2 escuchas'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  test('makeAvatarThumbnail yields a small 128px square', () async {
    final out = await runIt(() async {
      final bytes = await makeAvatarThumbnail(await _png(400, 200));
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = (await codec.getNextFrame()).image;
      return (bytes.length, frame.width, frame.height);
    });
    expect(out.$1, lessThanOrEqualTo(24 * 1024));
    expect((out.$2, out.$3), (128, 128));
  });

  test('makeAvatarThumbnail rejects garbage and huge input', () async {
    await expectLater(
      makeAvatarThumbnail(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(isA<AvatarException>()),
    );
    await expectLater(
      makeAvatarThumbnail(Uint8List(9 * 1024 * 1024)),
      throwsA(isA<AvatarException>()),
    );
  });

  test('AppController persists and reloads the profile', () async {
    final c = await createTestController();
    await c.setProfileName('  Ana\u202e María  ${'x' * 40}');
    expect(c.profileName.length, lessThanOrEqualTo(24));
    expect(c.profileName, startsWith('Ana'));
    await c.setProfileAvatar(Uint8List.fromList([1, 2, 3]));
    final c2 = AppController(
      audio: FakeAudio(),
      source: FakeSource(),
      database: LibraryDatabase.memory(),
      preferences: c.preferences,
      supportDirectory: c.supportDirectory,
    );
    await c2.initialize(mediaControls: false);
    expect(c2.profileName, c.profileName);
    expect(c2.profileAvatar, [1, 2, 3]);
    await c.setProfileAvatar(null);
    expect(
      File('${c.supportDirectory.path}/profile_avatar.bin').existsSync(),
      isFalse,
    );
    c2.dispose();
    await closeTestController(c);
  });

  testWidgets('settings field saves the name', (tester) async {
    final c = await tester.runAsync(createTestController) as AppController;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProfileSettings(controller: c)),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-name-field')),
      'Luna',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(c.profileName, 'Luna');
    expect(find.byKey(const ValueKey('profile-choose-photo')), findsOneWidget);
  });
}

Future<T> runIt<T>(Future<T> Function() f) => f();
