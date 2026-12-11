import 'dart:convert';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/friends/data/friends_data.dart';
import 'package:flutter_test/flutter_test.dart';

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
    foreground: () => false,
  );
}

void main() {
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
