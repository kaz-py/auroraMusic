import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';
import 'package:aurora_music/features/account/presentation/account_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cloud_fakes.dart';
import 'support/fakes.dart';
import 'support/snapshot_fakes.dart';

class _NoopStore implements SnapshotLocalStore {
  @override
  Future<bool> apply(
    String userId,
    LocalSnapshot local,
    Map<String, SnapshotItem> merged,
  ) async => false;

  @override
  Future<LocalSnapshot> read(String userId) async =>
      const LocalSnapshot(items: {}, dirty: false);
}

const _identity = CloudIdentity(
  id: 'discord:7',
  username: 'ana',
  avatarUrl: 'https://cdn.discordapp.com/avatars/7/hash.png?size=128',
);

void main() {
  late AppController controller;

  setUp(() async {
    controller = await createTestController();
  });
  tearDown(() => closeTestController(controller));

  Future<void> pumpAccount(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: const TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: AccountSettings(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('Discord sign-in works on a narrow phone and enlarged text', (
    tester,
  ) async {
    final http = FakeCloudHttp()
      ..handler = (_) async => const CloudHttpResponse(200, '{}');
    final auth = FakeAuthService()
      ..signedIn = false
      ..identity = null;
    auth.onSignIn = () async {
      auth.identity = _identity;
      auth.notify();
    };
    final accounts = AccountService(
      config: const CloudConfig(
        cloudUrl: 'https://aurora.test',
        discordClientId: '1234567890',
      ),
      auth: auth,
      http: http,
    );
    addTearDown(accounts.dispose);
    controller.accounts = accounts;

    await pumpAccount(tester, const Size(360, 740));

    expect(find.text('Iniciar sesión con Discord'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('account-sign-in')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(auth.signIns, 1);
    expect(find.text('ana'), findsOneWidget);
    expect(find.text('Cerrar sesión'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paused sync shows the Spanish message on a narrow phone', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final accounts = AccountService(
      config: const CloudConfig(
        cloudUrl: 'https://aurora.test',
        discordClientId: '1234567890',
      ),
      auth: FakeAuthService(identity: _identity),
      http: FakeCloudHttp()
        ..handler = (_) async => const CloudHttpResponse(200, '{}'),
    );
    await accounts.init();
    addTearDown(accounts.dispose);
    controller.accounts = accounts;
    final remote = FakeSnapshotRemote()..paused = true;
    final sync = SnapshotSyncService(
      accounts: accounts,
      preferences: preferences,
      remote: remote,
      store: _NoopStore(),
      onPulled: () async {},
      clock: () => DateTime.utc(2026, 1, 1, 12),
    );
    addTearDown(sync.dispose);
    controller.sync = sync;

    await pumpAccount(tester, const Size(360, 740));

    expect(find.text(CloudBudgetExceeded.message), findsOneWidget);
    expect(find.text('En pausa hasta mañana'), findsOneWidget);
    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'En pausa hasta mañana'),
    );
    expect(button.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing cloud configuration explains what to compile', (
    tester,
  ) async {
    final accounts = AccountService(
      config: null,
      auth: FakeAuthService(),
      http: FakeCloudHttp(),
    );
    addTearDown(accounts.dispose);
    controller.accounts = accounts;

    await pumpAccount(tester, const Size(360, 740));

    expect(
      find.textContaining('AURORA_CLOUD_URL y AURORA_DISCORD_CLIENT_ID'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('account-sign-in')), findsNothing);
  });
}
