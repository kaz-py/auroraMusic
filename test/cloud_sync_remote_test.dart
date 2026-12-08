import 'dart:convert';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/cloud_sync_remote.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cloud_fakes.dart';

const _config = CloudConfig(
  cloudUrl: 'https://aurora.test',
  discordClientId: '1234567890',
);

const _identity = CloudIdentity(id: 'discord:1', username: 'ana');

Future<(CloudSyncRemote, FakeCloudHttp, SharedPreferences)> _remote({
  required Future<Object> Function(FakeCloudCall call) handler,
  int pageSize = 500,
  RequestBudget? budget,
  SharedPreferences? preferences,
}) async {
  if (preferences == null) SharedPreferences.setMockInitialValues({});
  final prefs = preferences ?? await SharedPreferences.getInstance();
  final http = FakeCloudHttp();
  http.handler = (call) async {
    final body = await handler(call);
    return CloudHttpResponse(200, jsonEncode(body));
  };
  final auth = FakeAuthService(identity: _identity);
  final api = CloudApi(config: _config, auth: auth, http: http);
  final remote = CloudSyncRemote(
    api: api,
    preferences: prefs,
    pageSize: pageSize,
    budget:
        budget ??
        RequestBudget(
          preferences: prefs,
          dailyLimit: 50,
          clock: () => DateTime.utc(2026, 1, 1, 12),
        ),
    clock: () => DateTime.utc(2026, 1, 1, 12),
  );
  return (remote, http, prefs);
}

Map<String, dynamic> _item(
  String kind,
  String id,
  int seq, {
  Map<String, dynamic>? payload,
  bool deleted = false,
}) => {
  'kind': kind,
  'item_id': id,
  'payload':
      payload ??
      {
        'track': {'id': id, 'title': id, 'artist': 'X'},
      },
  'updated_at': 1000 + seq,
  'device_id': 'other',
  'deleted': deleted,
  'seq': seq,
};

void main() {
  group('CloudSyncRemote', () {
    test(
      'pages with the Worker seq cursor and keeps per-kind cursors',
      () async {
        var requests = 0;
        final (remote, http, preferences) = await _remote(
          pageSize: 2,
          handler: (call) async {
            expect(call.method, 'GET');
            expect(call.url.path, '/sync');
            requests++;
            final since = int.parse(call.url.queryParameters['since']!);
            if (since == 0) {
              return {
                'items': [
                  _item('favorites', 'a', 1),
                  // A different kind still advances the shared server cursor.
                  _item('playlists', 'p', 2),
                ],
                'next': 2,
                'seq': 3,
              };
            }
            expect(since, 2);
            return {
              'items': [_item('favorites', 'b', 3)],
              'next': 3,
              'seq': 3,
            };
          },
        );

        final rows = await remote.pull('user_favorites', null, 10);
        expect(rows.map((row) => row['track_id']), ['a', 'b']);
        expect(requests, 2);
        expect(remote.cursorFor('favorites'), 3);
        expect(preferences.getInt('cloud.sync.seq.discord:1.favorites'), 3);
        expect(
          http.calls.first.headers['Authorization'],
          'Bearer access-token',
        );
      },
    );

    test('pushes at most 200 items per request', () async {
      final (remote, http, _) = await _remote(
        handler: (call) async {
          expect(call.method, 'POST');
          final items = call.json!['items'] as List;
          expect(items, hasLength(200));
          return {'accepted': 200, 'seq': 200};
        },
      );
      final rows = [
        for (var i = 0; i < 250; i++)
          {
            'track_id': 'track_$i',
            'track': {'id': 'track_$i'},
            'updated_at': 1000 + i,
            'deleted': false,
          },
      ];
      final back = await remote.push(
        'user_favorites',
        'user_id,track_id',
        rows,
      );
      expect(back, hasLength(200));
      expect(http.calls.single.json!['items'], hasLength(200));
    });

    test('stops when the daily device budget is exhausted', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final budget = RequestBudget(
        preferences: preferences,
        dailyLimit: 1,
        clock: () => DateTime.utc(2026, 1, 1, 12),
      );
      final (remote, _, _) = await _remote(
        budget: budget,
        preferences: preferences,
        handler: (_) async => {
          'items': [_item('favorites', 'a', 1)],
          'next': 1,
          'seq': 1,
        },
      );
      await remote.pull('user_favorites', null, 10);
      expect(budget.remaining, 0);
      expect(
        () => remote.push('user_favorites', 'user_id,track_id', [
          {
            'track_id': 'b',
            'track': {'id': 'b'},
            'updated_at': 2,
            'deleted': false,
          },
        ]),
        throwsA(
          isA<CloudBudgetExceeded>().having(
            (e) => e.toString(),
            'message',
            CloudBudgetExceeded.message,
          ),
        ),
      );
    });

    test('syncs the vetoes kind generically', () async {
      final (remote, _, _) = await _remote(
        handler: (_) async => {
          'items': [
            _item('vetoes', 'track-x', 1, payload: {'track_id': 'track-x'}),
          ],
          'next': 1,
          'seq': 1,
        },
      );
      final rows = await remote.pull('user_vetoes', null, 10);
      expect(rows.single['item_id'], 'track-x');
      expect(rows.single['track_id'], 'track-x');
    });
  });
}
