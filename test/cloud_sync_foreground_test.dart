import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/application/sync_service.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cloud_fakes.dart';

class _CountingRemote implements SyncRemote {
  int pulls = 0;

  @override
  Future<List<Map<String, dynamic>>> pull(
    String table,
    String? since,
    int limit,
  ) async {
    pulls++;
    return const [];
  }

  @override
  Future<List<Map<String, dynamic>>> push(
    String table,
    String conflict,
    List<Map<String, dynamic>> rows,
  ) async => const [];
}

Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(condition(), isTrue, reason: 'timed out');
}

void main() {
  test(
    'automatic pulls happen only while the app is in the foreground',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = LibraryDatabase.memory();
      addTearDown(database.close);
      final http = FakeCloudHttp()
        ..handler = (_) async => const CloudHttpResponse(200, '{}');
      final accounts = AccountService(
        config: const CloudConfig(
          cloudUrl: 'https://aurora.test',
          discordClientId: '1234567890',
        ),
        auth: FakeAuthService(
          identity: const CloudIdentity(id: 'discord:1', username: 'ana'),
        ),
        http: http,
      );
      await accounts.init();
      addTearDown(accounts.dispose);

      final remote = _CountingRemote();
      final sync = SyncService(
        accounts: accounts,
        database: database,
        preferences: preferences,
        onPulled: () async {},
        remote: remote,
        pullEvery: const Duration(milliseconds: 20),
        debounce: const Duration(hours: 1),
      );
      addTearDown(sync.dispose);

      sync.start();
      await _until(() => remote.pulls > 0);
      final afterStart = remote.pulls;

      sync.didChangeAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(remote.pulls, afterStart, reason: 'never pulls in background');

      sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await _until(() => remote.pulls > afterStart);
    },
  );
}
