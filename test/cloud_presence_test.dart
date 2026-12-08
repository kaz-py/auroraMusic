import 'dart:convert';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/application/presence_service.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/cloud_fakes.dart';

const _identity = CloudIdentity(id: 'discord:1', username: 'ana');

Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(condition(), isTrue, reason: 'timed out');
}

void main() {
  test('presence includes the track and follows the foreground', () async {
    final http = FakeCloudHttp();
    http.handler = (call) async {
      expect(call.url.path, '/presence');
      return CloudHttpResponse(200, jsonEncode(call.json));
    };
    final api = CloudApi(
      config: const CloudConfig(
        cloudUrl: 'https://aurora.test',
        discordClientId: '1234567890',
      ),
      auth: FakeAuthService(identity: _identity),
      http: http,
    );
    final presence = CloudPresenceService(
      api: api,
      interval: const Duration(hours: 1),
    );
    addTearDown(presence.dispose);

    await presence.update(
      status: 'online',
      title: 'Canción',
      artist: 'Artista',
    );
    expect(http.calls.last.json!['track'], {
      'title': 'Canción',
      'artist': 'Artista',
    });

    presence.setForeground(true);
    await _until(() => http.calls.length >= 2);
    expect(http.calls.last.json!['status'], 'online');
    expect(http.calls.last.json!['track'], isNotNull);

    presence.setForeground(false);
    await _until(() => http.calls.length >= 3);
    expect(http.calls.last.json!['status'], 'offline');
  });
}
