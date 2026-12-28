import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:aurora_music/features/account/domain/auth_service.dart';

/// Tokens live only in the platform keystore (Keychain / Keystore / DPAPI).
class SecureTokenStorage implements TokenStorage {
  const SecureTokenStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const _tokensKey = 'aurora.cloud.session.tokens';
  static const _identityKey = 'aurora.cloud.session.identity';

  final FlutterSecureStorage _storage;

  @override
  Future<AuthTokens?> readTokens() async {
    try {
      final raw = await _storage.read(key: _tokensKey);
      if (raw == null) return null;
      return AuthTokens.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeTokens(AuthTokens tokens) =>
      _storage.write(key: _tokensKey, value: jsonEncode(tokens.toJson()));

  @override
  Future<CloudIdentity?> readIdentity() async {
    try {
      final raw = await _storage.read(key: _identityKey);
      if (raw == null) return null;
      return CloudIdentity.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeIdentity(CloudIdentity identity) =>
      _storage.write(key: _identityKey, value: jsonEncode(identity.toJson()));

  @override
  Future<void> clear() async {
    for (final key in const [_tokensKey, _identityKey]) {
      try {
        await _storage.delete(key: key);
      } catch (_) {
        // A locked keystore must not prevent signing out locally.
      }
    }
  }
}

/// Single-use loopback HTTP server for the desktop OAuth redirect.
///
/// It accepts exactly one callback to `/callback`, validates `state`, answers
/// with a tiny page and closes itself. The fixed port is required because
/// Discord matches the registered redirect URI exactly.
class LoopbackCallbackServer {
  LoopbackCallbackServer({this.fixedPort = 0});

  final int fixedPort;
  HttpServer? _server;
  int _port = 0;
  bool _waited = false;
  bool _closed = false;
  final _done = Completer<String>();

  int get port => _port;
  Uri get redirectUri => Uri.parse('http://127.0.0.1:$_port/callback');

  /// Binds to loopback. With a fixed port, a bind failure is fatal: using a
  /// random port would not match the URI registered with Discord.
  Future<void> start() async {
    if (_server != null) return;
    try {
      _server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        fixedPort,
        backlog: 4,
      );
    } on SocketException {
      if (fixedPort == 0) rethrow;
      throw AuthException(
        'El puerto $fixedPort está ocupado. Cierra el otro programa que lo '
        'usa e inténtalo de nuevo.',
      );
    }
    _port = _server!.port;
    _server!.listen(_handle, onError: (_) => _fail());
  }

  void _handle(HttpRequest request) async {
    if (_closed) return;
    if (request.method != 'GET' || request.uri.path != '/callback') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final query = request.uri.queryParameters;
    final error = query['error'];
    final code = query['code'];
    final state = query['state'];
    if (error != null || code == null || code.isEmpty || state == null) {
      await _respond(request, HttpStatus.badRequest, 'No se pudo completar.');
      _fail('El navegador canceló el inicio de sesión.');
      return;
    }
    if (!_stateMatches(state)) {
      await _respond(request, HttpStatus.badRequest, 'Solicitud no válida.');
      _fail('La respuesta de autorización no es válida (state).');
      return;
    }
    await _respond(request, HttpStatus.ok, 'Listo, ya puedes volver a Aurora');
    if (!_done.isCompleted) _done.complete(code);
    await close();
  }

  String? _expectedState;
  bool _stateMatches(String state) {
    final expected = _expectedState;
    if (expected == null || expected.length != state.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ state.codeUnitAt(i);
    }
    return difference == 0;
  }

  Future<void> _respond(HttpRequest request, int status, String text) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.html;
    request.response.write(
      '<!doctype html><meta charset="utf-8">'
      '<title>Aurora</title><p>$text</p>',
    );
    await request.response.close();
  }

  void cancel() {
    if (!_done.isCompleted) _fail('El inicio de sesión se canceló.');
  }

  void _fail([String message = 'El inicio de sesión no se completó.']) {
    if (!_done.isCompleted) _done.completeError(AuthException(message));
    unawaited(close());
  }

  /// Waits for the single callback, validating `state`, then closes the server.
  Future<String> waitForCode({
    required String expectedState,
    Duration timeout = const Duration(minutes: 5),
  }) {
    if (_waited) {
      throw StateError('LoopbackCallbackServer is single-use');
    }
    _waited = true;
    _expectedState = expectedState;
    return _done.future.timeout(
      timeout,
      onTimeout: () {
        _fail('El inicio de sesión caducó. Inténtalo de nuevo.');
        throw AuthException('El inicio de sesión caducó. Inténtalo de nuevo.');
      },
    );
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {
        // Already closed.
      }
    }
  }
}
