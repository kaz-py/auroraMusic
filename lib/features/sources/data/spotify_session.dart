import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../account/data/auth_storage.dart';
import '../../account/data/cloud_http.dart';
import '../../account/data/pkce.dart';
import '../domain/spotify_models.dart';

class SpotifyException extends SpotifyMetadataException {
  const SpotifyException(super.message, {this.status});

  final int? status;
}

/// One PKCE session per installation. Only the refresh token needs persistence.
class SpotifySession {
  SpotifySession({
    this.http = const IoCloudHttpTransport(maxResponseBytes: 4 * 1024 * 1024),
    this.storage = const FlutterSecureStorage(),
    this.launcher = _launch,
  });

  static final shared = SpotifySession();
  static const _key = 'spotify.oauth';
  static const _port = 53683;
  static const redirect = 'http://127.0.0.1:$_port/callback';
  static const _scopes =
      'user-read-private user-read-playback-state '
      'user-modify-playback-state user-library-read user-library-modify '
      'playlist-read-private playlist-read-collaborative '
      'playlist-modify-private playlist-modify-public';
  static const _loginRequired = SpotifyException(
    'Conecta Spotify en Ajustes para continuar.',
    status: 401,
  );

  final CloudHttpTransport http;
  final FlutterSecureStorage storage;
  final Future<bool> Function(Uri url) launcher;
  String? _clientId;
  String? _refreshToken;
  String? _accessToken;
  DateTime? _expires;
  DateTime? _retryAt;
  Future<void>? _loading;
  Future<void>? _refreshing;
  LoopbackCallbackServer? _login;
  int _revision = 0;
  int get revision => _revision;

  bool get connected => _refreshToken != null;
  String get clientId =>
      _clientId ?? const String.fromEnvironment('SPOTIFY_CLIENT_ID');

  static Future<bool> _launch(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  Future<void> restore() =>
      _loading ??= _read().onError((Object error, StackTrace stack) {
        _loading = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<void> _read() async {
    final raw = await storage.read(key: _key);
    if (raw == null) return;
    try {
      if (jsonDecode(raw) case {
        'client_id': String id,
        'refresh_token': String token,
      } when id.isNotEmpty && token.isNotEmpty) {
        _clientId = id;
        _refreshToken = token;
        return;
      }
    } on FormatException {
      // A corrupt credential must not block a new login.
    }
    await storage.delete(key: _key);
  }

  Future<void> connect(String id) async {
    await restore();
    if (!RegExp(r'^[a-zA-Z0-9]{32}$').hasMatch(id)) {
      throw const SpotifyException(
        'Revisa el Client ID de Spotify (32 caracteres).',
      );
    }
    final pkce = PkcePair.generate();
    final state = randomOAuthState();
    final server = LoopbackCallbackServer(fixedPort: _port);
    await server.start();
    _login = server;
    final url = Uri.https('accounts.spotify.com', '/authorize', {
      'response_type': 'code',
      'client_id': id,
      'redirect_uri': redirect,
      'scope': _scopes,
      'state': state,
      'code_challenge_method': 'S256',
      'code_challenge': pkce.challenge,
    });
    late final String code;
    try {
      final callback = server.waitForCode(expectedState: state);
      callback.ignore(); // A callback may arrive before the browser returns.
      if (!await launcher(url)) {
        throw const SpotifyException('No se pudo abrir el navegador.');
      }
      code = await callback;
    } finally {
      _login = null;
      server.cancel();
      await server.close();
    }
    await _exchange(id, {
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirect,
      'code_verifier': pkce.verifier,
    });
    _revision++;
  }

  void cancelLogin() => _login?.cancel();

  Future<void> disconnect() async {
    cancelLogin();
    await _refreshing?.then<void>((_) {}, onError: (Object _) {});
    await _clear();
    _clientId = null;
  }

  Future<void> _clear() async {
    _revision++;
    _accessToken = null;
    _refreshToken = null;
    _retryAt = null;
    await storage.delete(key: _key);
  }

  Future<void> _exchange(String id, Map<String, String> fields) async {
    final response = await http.send(
      'POST',
      Uri.https('accounts.spotify.com', '/api/token'),
      headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: Uri(queryParameters: {'client_id': id, ...fields}).query,
    );
    final data = response.json;
    if (response.statusCode == 400 && data?['error'] == 'invalid_grant') {
      if (fields.containsKey('refresh_token')) await _clear();
      throw _loginRequired;
    }
    _check(response);
    final refresh = data?['refresh_token'] ?? fields['refresh_token'];
    final access = data?['access_token'];
    final expires = data?['expires_in'];
    if (refresh is! String ||
        refresh.isEmpty ||
        access is! String ||
        access.isEmpty ||
        expires is! int ||
        expires <= 0) {
      throw const SpotifyException('Spotify no devolvió una sesión válida.');
    }
    if (refresh != _refreshToken || id != _clientId) {
      await storage.write(
        key: _key,
        value: jsonEncode({'client_id': id, 'refresh_token': refresh}),
      );
    }
    _clientId = id;
    _refreshToken = refresh;
    _accessToken = access;
    _expires = DateTime.now().add(Duration(seconds: expires - 30));
  }

  Future<void> _refresh() {
    if (!connected) throw _loginRequired;
    return _refreshing ??= _exchange(clientId, {
      'grant_type': 'refresh_token',
      'refresh_token': _refreshToken!,
    }).whenComplete(() => _refreshing = null);
  }

  Future<Object?> request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object>? body,
  }) async {
    await restore();
    final remaining = _retryAt?.difference(DateTime.now()).inMilliseconds;
    if (remaining != null && remaining > 0) {
      throw _rateLimit((remaining / 1000).ceil());
    }
    if (_accessToken == null || !DateTime.now().isBefore(_expires!)) {
      await _refresh();
    }
    final url = Uri.https('api.spotify.com', '/v1/$path', query);
    final payload = body == null ? null : jsonEncode(body);
    Future<CloudHttpResponse> send(String token) => http.send(
      method,
      url,
      headers: {'Authorization': 'Bearer $token'},
      body: payload,
    );
    final token = _accessToken;
    if (token == null) throw _loginRequired;
    final revision = _revision;
    var response = await send(token);
    if (revision != _revision) throw _loginRequired;
    if (response.statusCode == 401) {
      if (_accessToken == token) await _refresh();
      final renewed = _accessToken;
      if (renewed == null) throw _loginRequired;
      response = await send(renewed);
      if (revision != _revision) throw _loginRequired;
      if (response.statusCode == 401 && renewed == _accessToken) {
        await _clear();
        throw _loginRequired;
      }
    }
    _check(response);
    return response.body.isEmpty ? null : jsonDecode(response.body);
  }

  SpotifyException _rateLimit(int seconds) => SpotifyException(
    'Límite de Spotify. Inténtalo de nuevo en $seconds s.',
    status: 429,
  );

  void _check(CloudHttpResponse response) {
    if (response.ok) return;
    final status = response.statusCode;
    final error = response.json?['error'];
    final reason = error is Map ? error['reason'] : null;
    if (status == 429) {
      if (reason == 'QUOTA_EXCEEDED') {
        throw const SpotifyException(
          'Se agotó la cuota de Spotify.',
          status: 429,
        );
      }
      final seconds = int.tryParse(response.headers['retry-after'] ?? '') ?? 30;
      _retryAt = DateTime.now().add(Duration(seconds: seconds));
      throw _rateLimit(seconds);
    }
    if (status == 403) {
      throw SpotifyException(
        reason == 'PREMIUM_REQUIRED' ||
                error.toString().toLowerCase().contains('premium')
            ? 'Para reproducir con Spotify Connect necesitas Spotify Premium.'
            : 'Spotify no permite esta acción. Revisa los permisos de tu cuenta y de la app.',
        status: status,
      );
    }
    throw SpotifyException(
      'Spotify no pudo completar la solicitud ($status).',
      status: status,
    );
  }
}
