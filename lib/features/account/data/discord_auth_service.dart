import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:url_launcher/url_launcher.dart';

import 'package:aurora_music/core/cloud_auth_links.dart';
import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/auth_storage.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/pkce.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';

/// Discord OAuth 2.0 public client using Authorization Code + PKCE (S256),
/// followed by an exchange with the Aurora Worker for its own session.
///
/// The Discord access token is used only to create the Worker session and is
/// discarded immediately. Aurora tokens live in [TokenStorage] (secure storage
/// in production) and are never logged.
class DiscordAuthService implements AuthService {
  DiscordAuthService({
    required this.config,
    TokenStorage? storage,
    CloudHttpTransport? http,
    Future<bool> Function(Uri url)? launcher,
    LoopbackCallbackServer Function()? loopback,
    DateTime Function()? clock,
    Random? random,
    String? deviceLabel,
  }) : storage = storage ?? const SecureTokenStorage(),
       http = http ?? const IoCloudHttpTransport(),
       launcher = launcher ?? _launchExternal,
       _loopback =
           loopback ??
           (() => LoopbackCallbackServer(fixedPort: config.loopbackPort)),
       _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure(),
       _deviceLabel = deviceLabel ?? Platform.operatingSystem;

  final CloudConfig config;
  final TokenStorage storage;
  final CloudHttpTransport http;
  final Future<bool> Function(Uri url) launcher;
  final LoopbackCallbackServer Function() _loopback;
  final DateTime Function() _clock;
  final Random _random;
  final String _deviceLabel;

  static final _sessionTimeout = Duration(minutes: 5);

  final _changes = StreamController<void>.broadcast();
  AuthTokens? _tokens;
  CloudIdentity? _identity;
  Future<void>? _refreshing;
  bool _initialized = false;

  @override
  bool get available => true;
  @override
  String? get unavailableReason => null;
  @override
  bool get signedIn => _tokens != null;
  @override
  CloudIdentity? get identity => _identity;
  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _tokens = await storage.readTokens();
    _identity = await storage.readIdentity();
    if (_tokens == null) return;
    try {
      if (_tokens!.isExpiring(_clock())) await _refresh();
      if (_identity == null) {
        // A session without an identity cannot be shown or used safely.
        await _clear();
        return;
      }
      _emit();
    } on AuthException catch (failure) {
      // Network problems keep the stored session; a rejected grant clears it.
      if (!failure.retryable) await _clear();
    }
  }

  @override
  Future<void> signIn() async {
    final pkce = PkcePair.generate(_random);
    final state = randomOAuthState(32, _random);
    late final Uri redirect;
    late final String code;
    if (Platform.isAndroid) {
      redirect = config.redirectUri;
      final callback = _guardUnhandled(
        CloudAuthLinks.stream
            .firstWhere((uri) => uri.host == 'auth-callback')
            .timeout(_sessionTimeout),
      );
      await _openBrowser(_authorizeUrl(redirect, pkce, state));
      code = _codeFrom((await callback).queryParameters, state);
    } else {
      final server = _loopback();
      await server.start();
      redirect = server.redirectUri;
      final wait = _guardUnhandled(
        server.waitForCode(expectedState: state, timeout: _sessionTimeout),
      );
      final opened = await launcher(_authorizeUrl(redirect, pkce, state));
      if (!opened) {
        await server.close();
        throw const AuthException(
          'No se pudo abrir el navegador para iniciar sesión.',
        );
      }
      try {
        code = await wait;
      } finally {
        await server.close();
      }
    }
    final discordToken = await _exchangeDiscord(code, pkce.verifier, redirect);
    await _createSession(discordToken);
    _emit();
  }

  /// Keeps a listener while the browser is open so a callback that fails
  /// before [signIn] awaits the future is not reported as unhandled.
  static Future<T> _guardUnhandled<T>(Future<T> future) {
    unawaited(future.then<void>((_) {}, onError: (Object _) {}));
    return future;
  }

  String _codeFrom(Map<String, String> query, String state) {
    final error = query['error'];
    if (error != null) {
      throw const AuthException('El inicio de sesión se canceló.');
    }
    final code = query['code'];
    final returned = query['state'];
    if (code == null || code.isEmpty || returned == null) {
      throw const AuthException('El inicio de sesión no se completó.');
    }
    if (!_constantTimeEquals(returned, state)) {
      throw const AuthException(
        'La respuesta de Discord no es válida (state).',
      );
    }
    return code;
  }

  /// Discord Authorization Code exchange. The returned refresh token is never
  /// stored: it belongs to Discord, not to Aurora.
  Future<String> _exchangeDiscord(
    String code,
    String verifier,
    Uri redirect,
  ) async {
    final response = await _send(
      'POST',
      config.discordTokenEndpoint,
      headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: _form({
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': redirect.toString(),
        'client_id': config.discordClientId,
        'code_verifier': verifier,
      }),
      service: 'Discord',
    );
    final body = response.json;
    final access = body?['access_token'];
    if (response.statusCode == 400 || response.statusCode == 401) {
      throw const AuthException(
        'La sesión de Discord caducó. Vuelve a iniciar sesión.',
      );
    }
    if (!response.ok || body == null || access is! String || access.isEmpty) {
      throw AuthException(
        'No se pudo completar el inicio de sesión con Discord '
        '(${response.statusCode}).',
        retryable: response.statusCode >= 500,
      );
    }
    return access;
  }

  /// Sends the Discord token once to the Worker and stores Aurora's session.
  Future<void> _createSession(String discordToken) async {
    final response = await _send(
      'POST',
      config.sessionEndpoint,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: _json({'access_token': discordToken, 'device_label': _deviceLabel}),
      service: 'Aurora',
    );
    final parsed = _sessionFrom(response);
    await storage.writeTokens(parsed.tokens);
    await storage.writeIdentity(parsed.identity);
    _tokens = parsed.tokens;
    _identity = parsed.identity;
  }

  @override
  Future<void> signOut() async {
    final refresh = _tokens?.refreshToken;
    if (refresh != null) {
      try {
        await _send(
          'POST',
          config.logoutEndpoint,
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: _json({'refresh_token': refresh}),
          service: 'Aurora',
        );
      } catch (_) {
        // Revocation is best effort; local state is cleared regardless.
      }
    }
    await _clear();
    _emit();
  }

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async {
    final tokens = _tokens;
    if (tokens == null) return null;
    if (!forceRefresh && !tokens.isExpiring(_clock())) {
      return tokens.accessToken;
    }
    await _refresh();
    return _tokens?.accessToken;
  }

  Future<void> _refresh() async {
    final running = _refreshing;
    if (running != null) return running;
    final future = _doRefresh();
    _refreshing = future;
    try {
      await future;
    } finally {
      _refreshing = null;
    }
  }

  Future<void> _doRefresh() async {
    final current = _tokens;
    if (current == null) return;
    final response = await _send(
      'POST',
      config.refreshEndpoint,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: _json({'refresh_token': current.refreshToken}),
      service: 'Aurora',
    );
    if (response.statusCode == 401) {
      await _clear();
      throw const AuthException('La sesión caducó. Vuelve a iniciar sesión.');
    }
    final parsed = _sessionFrom(response);
    // Persist the rotated refresh token before any further request can use it.
    await storage.writeTokens(parsed.tokens);
    await storage.writeIdentity(parsed.identity);
    _tokens = parsed.tokens;
    _identity = parsed.identity;
    _emit();
  }

  Future<CloudHttpResponse> _send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    required String service,
  }) async {
    try {
      return await http.send(method, url, headers: headers, body: body);
    } on SocketException {
      throw AuthException('Sin conexión con $service.', retryable: true);
    } on TimeoutException {
      throw AuthException(
        '$service tardó demasiado en responder.',
        retryable: true,
      );
    }
  }

  _ParsedSession _sessionFrom(CloudHttpResponse response) {
    final body = response.json;
    if (!response.ok || body == null) {
      if (response.statusCode == 401) {
        throw const AuthException('La sesión caducó. Vuelve a iniciar sesión.');
      }
      if (response.statusCode == 429) {
        throw const AuthException('Demasiados intentos. Espera unos minutos.');
      }
      throw AuthException(
        'No se pudo completar la sesión con Aurora (${response.statusCode}).',
        retryable: response.statusCode >= 500,
      );
    }
    final access = body['access_token'];
    final refresh = body['refresh_token'];
    final expires = body['expires_in'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty) {
      throw const AuthException('Aurora no devolvió los tokens esperados.');
    }
    final identity = CloudIdentity.fromJson(body['user']);
    if (identity == null) {
      throw const AuthException('Aurora devolvió un perfil no válido.');
    }
    final seconds = expires is num ? expires.toInt() : 3600;
    return _ParsedSession(
      AuthTokens(
        accessToken: access,
        refreshToken: refresh,
        expiresAt: _clock().toUtc().add(Duration(seconds: seconds)),
        tokenType: body['token_type'] is String
            ? body['token_type'] as String
            : 'Bearer',
      ),
      identity,
    );
  }

  Uri _authorizeUrl(Uri redirect, PkcePair pkce, String state) =>
      config.discordAuthorizeEndpoint.replace(
        queryParameters: {
          'response_type': 'code',
          'client_id': config.discordClientId,
          'redirect_uri': redirect.toString(),
          'scope': CloudConfig.scopes.join(' '),
          'state': state,
          'code_challenge': pkce.challenge,
          'code_challenge_method': 'S256',
        },
      );

  Future<void> _openBrowser(Uri url) async {
    final opened = await launcher(url);
    if (!opened) {
      throw const AuthException(
        'No se pudo abrir el navegador para iniciar sesión.',
      );
    }
  }

  Future<void> _clear() async {
    _tokens = null;
    _identity = null;
    await storage.clear();
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  static String _form(Map<String, String> values) => values.entries
      .map(
        (e) =>
            '${Uri.encodeQueryComponent(e.key)}='
            '${Uri.encodeQueryComponent(e.value)}',
      )
      .join('&');

  static String _json(Map<String, Object?> value) => jsonEncode(value);

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  static Future<bool> _launchExternal(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  @override
  Future<void> dispose() async {
    await _changes.close();
  }
}

class _ParsedSession {
  const _ParsedSession(this.tokens, this.identity);
  final AuthTokens tokens;
  final CloudIdentity identity;
}
