import 'dart:convert';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/friends/data/friends_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aurora_music/features/friends/application/friends_service.dart';

import 'support/cloud_fakes.dart';

CloudHttpResponse _ok(Object body) => CloudHttpResponse(200, jsonEncode(body));

/// Answers with the exact shapes the Worker returns (see cloud/src/routes).
CloudFriendsData _data(FakeCloudHttp http) {
  http.handler = (call) async {
    switch (call.url.path) {
      case '/users/search':
        return _ok({
          'users': [
            {'id': 'discord:2', 'username': 'beto', 'avatar_url': null},
            {'id': 'discord:1', 'username': 'ana', 'avatar_url': null},
          ],
        });
      case '/friends':
        return _ok({
          'friends': [
            {'id': 'discord:3', 'username': 'caro', 'avatar_url': null},
          ],
        });
      case '/friends/requests':
        return _ok({
          'requests': [
            {
              'id': 'req-1',
              'from_id': 'discord:2',
              'to_id': 'discord:1',
              'status': 'pending',
              'created_at': 1700000000000,
              'other_id': 'discord:2',
              'other_username': 'beto',
              'other_avatar_url': null,
            },
          ],
        });
    }
    return const CloudHttpResponse(404, '{}');
  };
  return CloudFriendsData(
    CloudApi(
      config: const CloudConfig(
        cloudUrl: 'https://aurora.test',
        discordClientId: '1234567890',
      ),
      auth: FakeAuthService(
        identity: const CloudIdentity(id: 'discord:1', username: 'ana'),
      ),
      http: http,
    ),
  );
}

void main() {
  testWidgets(
    '25 friends: no polling, one shared refresh, seen survives reopening',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final http = FakeCloudHttp();
      final data = _data(http);
      final now = DateTime.now().millisecondsSinceEpoch;
      http.handler = (call) async => switch (call.url.path) {
        '/friends' => _ok({
          'friends': [
            for (var i = 0; i < 25; i++) {'id': 'p$i', 'username': 'name$i'},
          ],
        }),
        '/friends/requests' => _ok({'requests': []}),
        '/messages' || '/messages/p1' => _ok({
          'messages': [
            {
              'id': 'msg',
              'from_id': 'p1',
              'to_id': 'discord:1',
              'kind': 'track',
              'body': jsonEncode({
                'id': 'a',
                'title': 'Song',
                'artist': 'Singer',
              }),
              'created_at': now,
              'expires_at': now + 86400000,
            },
          ],
        }),
        _ => throw StateError('unexpected request'),
      };
      final auth = ValueNotifier<String?>(null);
      final f = FriendsService(
        auth: auth,
        currentUid: () => auth.value,
        dataFor: (_) => data,
        avatarUrl: (v) => v,
      );
      addTearDown(f.dispose);
      auth.value = 'discord:1';
      await tester.pump(const Duration(hours: 1));
      expect(http.calls, isEmpty);
      await Future.wait([f.refresh(), f.refresh()]);
      expect(http.calls.map((c) => c.url.path), [
        '/friends',
        '/friends/requests',
        '/messages',
      ]);
      expect(f.friends, hasLength(25));
      await f.loadOlderWith('p1', first: true);
      expect(http.calls, hasLength(4));
      await f.markSeen(['msg']);
      await tester.pump(const Duration(hours: 1));
      expect(http.calls, hasLength(4));
      final fresh = CloudFriendsData(data.api);
      expect((await fresh.listShares(limit: 50)).single['seen'], true);
    },
  );
  test('search reads the Worker ids and skips the caller', () async {
    final http = FakeCloudHttp();
    final found = await _data(
      http,
    ).searchProfiles('Be', excludeId: 'discord:1');
    expect(found, isEmpty, reason: 'too short, no request');
    expect(http.calls, isEmpty);

    final users = await _data(
      http,
    ).searchProfiles(' BET ', excludeId: 'discord:1');
    expect(users.map((user) => user['username']), ['beto']);
    expect(http.calls.single.url.queryParameters['q'], 'bet');
  });

  test('requests and friends load with the Worker response shapes', () async {
    final rows = await _data(FakeCloudHttp()).listRequests();
    expect(rows.map((row) => row['status']), ['accepted', 'pending']);
    expect(rows.last['id'], 'req-1');
    expect(rows.last['from_id'], 'discord:2');
  });
}
