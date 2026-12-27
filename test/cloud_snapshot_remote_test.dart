import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/cloud_snapshot_remote.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';
import 'package:aurora_music/features/account/data/snapshot_budget.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cloud_fakes.dart';

const _config = CloudConfig(
  cloudUrl: 'https://aurora.test',
  discordClientId: '1234567890',
);
const _identity = CloudIdentity(id: 'discord:1', username: 'ana');

Future<(CloudSnapshotRemote, FakeCloudHttp, SharedPreferences)> _remote({
  required Future<CloudHttpResponse> Function(FakeCloudCall call) handler,
  SnapshotBudget? budget,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final http = FakeCloudHttp()..handler = handler;
  final api = CloudApi(
    config: _config,
    auth: FakeAuthService(identity: _identity),
    http: http,
  );
  final remote = CloudSnapshotRemote(
    api: api,
    preferences: preferences,
    deviceId: 'device_a',
    budget:
        budget ??
        SnapshotBudget(
          preferences: preferences,
          clock: () => DateTime.utc(2026, 1, 1, 12),
        ),
  );
  return (remote, http, preferences);
}

Uint8List _gzipSnapshot(Map<String, SnapshotItem> items) => Uint8List.fromList(
  gzip.encode(utf8.encode(jsonEncode(encodeSnapshotDocument(items)))),
);

SnapshotItem _item(String kind, String id, int updatedAt) => SnapshotItem(
  kind: kind,
  id: id,
  payload: {'id': id},
  updatedAt: updatedAt,
  deviceId: 'device_a',
  deleted: false,
);

void main() {
  test('oversize gzip is refused before any PUT', () async {
    final (remote, http, _) = await _remote(
      handler: (_) async => throw StateError('unexpected network'),
    );
    final rng = Random(1);
    final item = SnapshotItem(
      kind: 'listenTracks',
      id: 'tracks',
      payload: {
        'blob': base64Encode(
          Uint8List.fromList(List.generate(1100000, (_) => rng.nextInt(256))),
        ),
      },
      updatedAt: 1,
      deviceId: 'device',
      deleted: false,
    );
    await expectLater(
      remote.upload(expectedVersion: 1, items: {item.key: item}),
      throwsA(isA<SnapshotTooLarge>()),
    );
    expect(http.calls, isEmpty);
  });
  test('downloads gzip with ETag and revalidates with If-None-Match', () async {
    final items = {'favorites:a': _item('favorites', 'a', 10)};
    final (remote, http, _) = await _remote(
      handler: (call) async {
        expect(call.method, 'GET');
        expect(call.url.path, '/sync/snapshot');
        if (call.headers['If-None-Match'] == null) {
          return CloudHttpResponse(
            200,
            '',
            headers: {'etag': '"3"'},
            bodyBytes: _gzipSnapshot(items),
          );
        }
        expect(call.headers['If-None-Match'], '3');
        return const CloudHttpResponse(
          304,
          '',
          headers: {'x-snapshot-version': '3'},
        );
      },
    );

    final first = await remote.download();
    expect(first, isA<SnapshotContent>());
    expect(first.version, 3);
    expect((first as SnapshotContent).items['favorites:a']!.id, 'a');

    final second = await remote.download(knownVersion: 3);
    expect(second, isA<SnapshotNotModified>());
    expect(http.calls, hasLength(2));
  });

  test('uploads gzip with If-Match and reports a 412 conflict', () async {
    final (remote, http, _) = await _remote(
      handler: (call) async {
        expect(call.method, 'PUT');
        expect(call.headers['If-Match'], '0');
        expect(call.headers['Content-Type'], 'application/gzip');
        expect(call.headers['X-Device-Id'], 'device_a');
        expect(call.bodyBytes, isNotNull);
        final decoded =
            jsonDecode(utf8.decode(gzip.decode(call.bodyBytes!)))
                as Map<String, dynamic>;
        expect(decoded['format'], 1);
        return const CloudHttpResponse(
          412,
          '{"error":"version_mismatch","version":4}',
        );
      },
    );

    await expectLater(
      remote.upload(
        expectedVersion: 0,
        items: {'favorites:a': _item('favorites', 'a', 10)},
      ),
      throwsA(
        isA<SnapshotConflict>().having((error) => error.version, 'version', 4),
      ),
    );
    expect(http.calls, hasLength(1));
  });

  test('returns 204 as no snapshot', () async {
    final (remote, _, _) = await _remote(
      handler: (_) async => const CloudHttpResponse(204, ''),
    );
    expect(await remote.download(), isA<SnapshotMissing>());
  });

  test('the device budget stops after 10 uploads and 20 downloads', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final clock = DateTime.utc(2026, 1, 1, 12);
    final budget = SnapshotBudget(preferences: preferences, clock: () => clock);
    for (var i = 0; i < 10; i++) {
      expect(budget.tryUpload(), isTrue);
    }
    expect(budget.tryUpload(), isFalse);
    expect(budget.paused, isTrue);
    for (var i = 0; i < 20; i++) {
      expect(budget.tryDownload(), isTrue);
    }
    expect(budget.tryDownload(), isFalse);
    expect(
      () => budget.consumeDownload(),
      throwsA(
        isA<CloudBudgetExceeded>().having(
          (error) => error.toString(),
          'message',
          CloudBudgetExceeded.message,
        ),
      ),
    );
    final tomorrow = SnapshotBudget(
      preferences: preferences,
      clock: () => clock.add(const Duration(days: 1)),
    );
    expect(tomorrow.paused, isFalse);
  });
}
