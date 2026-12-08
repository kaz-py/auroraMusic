import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/auth_storage.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/discord_auth_service.dart';
import 'package:aurora_music/features/account/data/pkce.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Call {
  _Call(this.method, this.url, this.headers, this.body);
  final String method;
  final Uri url;
  final Map<String, String> headers;
  final String? body;

  Map<String, dynamic>? get json {
    try {
      final value = jsonDecode(body ?? '');
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }
}

class _FakeHttp implements CloudHttpTransport {
  final calls = <_Call>[];
  Future<CloudHttpResponse> Function(_Call call)? handler;

  @override
  Future<CloudHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    Duration timeout = const Duration(seconds: 20),
  }) {
    final call = _Call(method, url, headers, body);
    calls.add(call);
    final resolved = handler;
    if (resolved == null) throw StateError('unexpected $method $url');
    return resolved(call);
  }

  @override
  Future<CloudHttpResponse> sendBytes(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    required List<int> body,
    Duration timeout = const Duration(seconds: 20),
  }) => send(
    method,
    url,
    headers: headers,
    body: utf8.decode(body, allowMalformed: true),
    timeout: timeout,
  );
}

class _FakeStorage implements TokenStorage {
  AuthTokens? tokens;
  CloudIdentity? identity;
  int clears = 0;

  @override
  Future<AuthTokens?> readTokens() async => tokens;
  @override
  Future<void> writeTokens(AuthTokens value) async => tokens = value;
  @override
  Future<CloudIdentity?> readIdentity() async => identity;
  @override
  Future<void> writeIdentity(CloudIdentity value) async => identity = value;
  @override
  Future<void> clear() async {
    clears++;
    tokens = null;
    identity = null;
  }
}

CloudConfig _config() => const CloudConfig(
  cloudUrl: 'https://aurora.test',
  discordClientId: '1234567890',
  loopbackPort: 0,
);

CloudHttpResponse _jsonResponse(Object body, [int status = 200]) =>
    CloudHttpResponse(status, jsonEncode(body));

AuthTokens _expiredTokens() => AuthTokens(
  accessToken: 'aurora-access-old',
  refreshToken: 'aurora-refresh-old',
  expiresAt: DateTime.utc(2020),
);

const _identity = CloudIdentity(
  id: 'discord:42',
  username: 'ana',
  avatarUrl: 'https://cdn.discordapp.com/avatars/42/hash.png?size=128',
);

Future<void> _sendCallback(
  LoopbackCallbackServer server,
  Map<String, String> query,
) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      server.redirectUri.replace(queryParameters: query),
    );
    final response = await request.close();
    await response.drain<void>();
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('PKCE', () {
    test('matches the RFC 7636 S256 vector', () {
      const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
      expect(
        PkcePair.challengeFor(verifier),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
    });

    test('generates a 43-character verifier and a matching challenge', () {
      final pair = PkcePair.generate(Random(7));
      expect(pair.verifier, hasLength(43));
      expect(pair.challenge, PkcePair.challengeFor(pair.verifier));
      expect(pair.matches(pair.verifier), isTrue);
      expect(pair.matches('${pair.verifier}x'), isFalse);
    });
  });

  group('loopback callback', () {
    test('is single use, validates state and shows the ready page', () async {
      final server = LoopbackCallbackServer();
      addTearDown(server.close);
      await server.start();
      final wait = server.waitForCode(expectedState: 'expected');
      await _sendCallback(server, {'code': 'code-1', 'state': 'expected'});
      expect(await wait, 'code-1');
      expect(
        () => server.waitForCode(expectedState: 'expected'),
        throwsStateError,
      );
    });

    test('rejects a mismatched state', () async {
      final server = LoopbackCallbackServer();
      addTearDown(server.close);
      await server.start();
      final wait = server.waitForCode(expectedState: 'expected');
      final expectation = expectLater(wait, throwsA(isA<AuthException>()));
      await _sendCallback(server, {'code': 'code-1', 'state': 'forged'});
      await expectation;
    });
  });

  group('DiscordAuthService', () {
    test(
      'runs Authorization Code + PKCE and stores only Aurora tokens',
      () async {
        final storage = _FakeStorage();
        final http = _FakeHttp();
        final server = LoopbackCallbackServer();
        Uri? authorize;
        http.handler = (call) async {
          if (call.url.host == 'discord.com') {
            expect(call.url.path, '/api/oauth2/token');
            expect(
              call.headers.entries
                  .firstWhere((e) => e.key.toLowerCase() == 'content-type')
                  .value,
              'application/x-www-form-urlencoded',
            );
            final form = Uri.splitQueryString(call.body!);
            expect(form['grant_type'], 'authorization_code');
            expect(form['code'], 'code-123');
            expect(form['client_id'], '1234567890');
            expect(form['code_verifier'], hasLength(43));
            expect(form.containsKey('client_secret'), isFalse);
            return _jsonResponse({
              'access_token': 'discord-access',
              'token_type': 'Bearer',
              'expires_in': 604800,
              'refresh_token': 'discord-refresh',
              'scope': 'identify',
            });
          }
          expect(call.url.path, '/v1/auth/discord');
          expect(call.json!['access_token'], 'discord-access');
          expect(call.json!['device_label'], 'linux');
          return _jsonResponse({
            'access_token': 'aurora-access-1',
            'refresh_token': 'aurora-refresh-1',
            'token_type': 'Bearer',
            'expires_in': 3600,
            'user': {
              'id': 'discord:42',
              'username': 'ana',
              'avatar_url':
                  'https://cdn.discordapp.com/avatars/42/hash.png?size=128',
            },
          });
        };
        final service = DiscordAuthService(
          config: _config(),
          storage: storage,
          http: http,
          random: Random(3),
          deviceLabel: 'linux',
          clock: () => DateTime.utc(2026, 1, 1, 12),
          loopback: () => server,
          launcher: (url) async {
            authorize = url;
            final state = url.queryParameters['state']!;
            await _sendCallback(server, {'code': 'code-123', 'state': state});
            return true;
          },
        );
        addTearDown(service.dispose);

        await service.signIn();

        expect(service.signedIn, isTrue);
        expect(service.identity?.id, 'discord:42');
        expect(storage.tokens?.accessToken, 'aurora-access-1');
        expect(storage.tokens?.refreshToken, 'aurora-refresh-1');
        expect(storage.identity?.username, 'ana');
        expect(http.calls, hasLength(2), reason: 'Discord token never reused');
        expect(authorize!.host, 'discord.com');
        expect(authorize!.path, '/oauth2/authorize');
        expect(authorize!.queryParameters['response_type'], 'code');
        expect(authorize!.queryParameters['scope'], 'identify');
        expect(authorize!.queryParameters['client_id'], '1234567890');
        expect(authorize!.queryParameters['code_challenge_method'], 'S256');
        expect(authorize!.queryParameters['code_challenge'], isNotEmpty);
        expect(
          authorize!.queryParameters['redirect_uri'],
          server.redirectUri.toString(),
        );
      },
    );

    test('rejects a forged state before exchanging the code', () async {
      final storage = _FakeStorage();
      final http = _FakeHttp();
      final server = LoopbackCallbackServer();
      final service = DiscordAuthService(
        config: _config(),
        storage: storage,
        http: http,
        loopback: () => server,
        launcher: (url) async {
          await _sendCallback(server, {
            'code': 'code-123',
            'state': 'not-the-state',
          });
          return true;
        },
      );
      addTearDown(service.dispose);
      await expectLater(
        service.signIn(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('state'),
          ),
        ),
      );
      expect(http.calls, isEmpty);
      expect(storage.tokens, isNull);
    });

    test('rotates the refresh token and stores the new one', () async {
      final storage = _FakeStorage()
        ..tokens = _expiredTokens()
        ..identity = _identity;
      final http = _FakeHttp();
      http.handler = (call) async {
        expect(call.url.path, '/v1/auth/refresh');
        expect(call.json!['refresh_token'], 'aurora-refresh-old');
        return _jsonResponse({
          'access_token': 'aurora-access-new',
          'refresh_token': 'aurora-refresh-new',
          'token_type': 'Bearer',
          'expires_in': 3600,
          'user': {
            'id': 'discord:42',
            'username': 'ana',
            'avatar_url': _identity.avatarUrl,
          },
        });
      };
      final service = DiscordAuthService(
        config: _config(),
        storage: storage,
        http: http,
        clock: () => DateTime.utc(2026, 1, 1, 12),
      );
      addTearDown(service.dispose);

      await service.init();

      expect(service.signedIn, isTrue);
      expect(await service.accessToken(), 'aurora-access-new');
      expect(storage.tokens?.refreshToken, 'aurora-refresh-new');
      expect(http.calls, hasLength(1), reason: 'refreshed once');
    });

    test(
      'clears a rejected refresh instead of keeping a dead session',
      () async {
        final storage = _FakeStorage()
          ..tokens = _expiredTokens()
          ..identity = _identity;
        final http = _FakeHttp()
          ..handler = (_) async =>
              _jsonResponse({'error': 'unauthorized'}, 401);
        final service = DiscordAuthService(
          config: _config(),
          storage: storage,
          http: http,
        );
        addTearDown(service.dispose);
        await service.init();
        expect(service.signedIn, isFalse);
        expect(storage.tokens, isNull);
        expect(storage.clears, greaterThan(0));
      },
    );

    test('sign-out revokes the refresh token and clears local state', () async {
      final storage = _FakeStorage()
        ..tokens = AuthTokens(
          accessToken: 'aurora-access-1',
          refreshToken: 'aurora-refresh-1',
          expiresAt: DateTime.utc(2026, 1, 1, 13),
        )
        ..identity = _identity;
      final http = _FakeHttp();
      http.handler = (call) async {
        expect(call.url.path, '/v1/auth/logout');
        expect(call.json!['refresh_token'], 'aurora-refresh-1');
        return const CloudHttpResponse(204, '');
      };
      final service = DiscordAuthService(
        config: _config(),
        storage: storage,
        http: http,
        clock: () => DateTime.utc(2026, 1, 1, 12),
      );
      addTearDown(service.dispose);
      await service.init();
      await service.signOut();
      expect(service.signedIn, isFalse);
      expect(storage.tokens, isNull);
      expect(http.calls, hasLength(1));
    });
  });
}
