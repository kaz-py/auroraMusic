import 'dart:async';
import 'dart:io';

import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/pkce.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/sources/data/spotify_session.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/spotify_fixture.dart';

Future<bool> _callback(Uri url, {bool forged = false}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      Uri.parse(url.queryParameters['redirect_uri']!).replace(
        queryParameters: {
          'code': 'test-code',
          'state': forged ? 'wrong' : url.queryParameters['state'],
        },
      ),
    );
    final result = await request.close();
    await result.drain<void>();
    expect(result.statusCode, forged ? 400 : 200);
    return true;
  } finally {
    client.close(force: true);
  }
}

void main() {
  const storage = FlutterSecureStorage();

  test('a damaged stored session permits a fresh authorization', () async {
    final http = OfflineSpotify(linked: false);
    await storage.write(key: 'spotify.oauth', value: '{invalid');
    await http.session.restore();
    expect(http.session.connected, isFalse);
    expect(await storage.read(key: 'spotify.oauth'), isNull);
    final session = SpotifySession(http: http, launcher: _callback);
    await session.connect(clientId);
    expect(session.connected, isTrue);
  });

  test(
    'PKCE validates the callback and stores only the renewable session',
    () async {
      final http = OfflineSpotify(linked: false);
      late Uri auth;
      final session = SpotifySession(
        http: http,
        launcher: (url) {
          auth = url;
          return _callback(url);
        },
      );
      await session.connect(clientId);
      expect(auth.host, 'accounts.spotify.com');
      expect(auth.path, '/authorize');
      final params = auth.queryParameters;
      expect(params['redirect_uri'], SpotifySession.redirect);
      expect(params['code_challenge_method'], 'S256');
      expect(
        params['scope']!.split(' '),
        containsAll([
          'user-library-read',
          'user-library-modify',
          'playlist-read-private',
          'playlist-modify-private',
          'user-read-playback-state',
          'user-modify-playback-state',
        ]),
      );
      final token = http.tokens.single;
      expect(token['code'], 'test-code');
      expect(token['client_id'], clientId);
      expect(
        params['code_challenge'],
        PkcePair.challengeFor(token['code_verifier']!),
      );
      expect(params, isNot(contains('code_verifier')));
      final saved = await storage.read(key: 'spotify.oauth');
      expect(saved, contains('rotated-1'));
      expect(saved, isNot(contains('access-1')));
      final restored = SpotifySession(http: http);
      await restored.request('GET', 'me');
      expect(http.tokens.last['refresh_token'], 'rotated-1');
      await restored.disconnect();
      expect(await storage.read(key: 'spotify.oauth'), isNull);
      await expectLater(
        restored.request('GET', 'me'),
        throwsA(isA<SpotifyException>()),
      );
      expect(http.calls, hasLength(1));
    },
  );

  test(
    'forged state, browser rejection and cancellation never exchange a code',
    () async {
      final http = OfflineSpotify(linked: false);
      final forged = SpotifySession(
        http: http,
        launcher: (url) => _callback(url, forged: true),
      );
      await expectLater(
        forged.connect(clientId),
        throwsA(isA<AuthException>()),
      );
      final rejected = SpotifySession(http: http, launcher: (_) async => false);
      await expectLater(
        rejected.connect(clientId),
        throwsA(isA<SpotifyException>()),
      );
      final opened = Completer<void>();
      final cancelled = SpotifySession(
        http: http,
        launcher: (_) async {
          opened.complete();
          return true;
        },
      );
      final login = cancelled.connect(clientId);
      await opened.future;
      cancelled.cancelLogin();
      await expectLater(login, throwsA(isA<AuthException>()));
      expect(http.tokens, isEmpty);
      expect(await storage.read(key: 'spotify.oauth'), isNull);
    },
  );

  test(
    'concurrent 401s share one refresh and retry with the rotated token',
    () async {
      final http = OfflineSpotify();
      final gate = Completer<void>();
      http.onQuery = (call) async {
        if (call.headers['Authorization'] == 'Bearer access-1') {
          if (http.calls.length == 2) gate.complete();
          await gate.future;
          return response({}, status: 401);
        }
        return response({'ok': true});
      };
      final results = await Future.wait([
        http.session.request('GET', 'me'),
        http.session.request('GET', 'me/tracks'),
      ]);
      expect(results, everyElement({'ok': true}));
      expect(http.tokens.map((form) => form['refresh_token']), [
        'saved',
        'rotated-1',
      ]);
      expect(http.calls, hasLength(4));
    },
  );

  test('a second 401 stops, clears credentials and requires login', () async {
    final http = OfflineSpotify()..onQuery = (_) => response({}, status: 401);
    await expectLater(
      http.session.request('GET', 'me'),
      throwsA(isA<SpotifyException>()),
    );
    expect(http.calls, hasLength(2));
    expect(http.session.connected, isFalse);
    expect(await storage.read(key: 'spotify.oauth'), isNull);
  });

  test(
    'a transient refresh error preserves the account; invalid_grant removes it',
    () async {
      final http = OfflineSpotify()..onToken = (_) => response({}, status: 503);
      await expectLater(
        http.session.request('GET', 'me'),
        throwsA(isA<SpotifyException>()),
      );
      expect(http.session.connected, isTrue);
      http.onToken = (_) => response({'error': 'invalid_grant'}, status: 400);
      await expectLater(
        http.session.request('GET', 'me'),
        throwsA(isA<SpotifyException>()),
      );
      expect(http.session.connected, isFalse);
      expect(await storage.read(key: 'spotify.oauth'), isNull);
    },
  );

  test(
    '429 blocks subsequent requests for Retry-After and hides body',
    () async {
      final http = OfflineSpotify()
        ..onQuery = (_) => response(
          {'error': 'sensitive'},
          status: 429,
          headers: {'retry-after': '120'},
        );
      for (final path in ['me', 'me/player']) {
        await expectLater(
          http.session.request('GET', path),
          throwsA(
            isA<SpotifyException>().having(
              (e) => e.message,
              'message',
              allOf(contains('120'), isNot(contains('sensitive'))),
            ),
          ),
        );
      }
      expect(http.calls, hasLength(1));
    },
  );

  test(
    'disconnect during an in-flight response prevents stale retries',
    () async {
      final http = OfflineSpotify();
      final started = Completer<void>();
      final result = Completer<CloudHttpResponse>();
      http.onQuery = (_) {
        started.complete();
        return result.future;
      };
      final call = http.session.request('GET', 'me');
      await started.future;
      await http.session.disconnect();
      result.complete(response({}, status: 401));
      await expectLater(call, throwsA(isA<SpotifyException>()));
      expect(http.tokens, hasLength(1));
    },
  );
}
