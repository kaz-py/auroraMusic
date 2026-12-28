import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/features/fmtracker/application/listen.dart';

class FmRequest {
  const FmRequest(this.method, this.uri, this.headers, this.body);
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
}

class FmResponse {
  const FmResponse(this.status, this.body, [this.headers = const {}]);
  final int status;
  final String body;

  /// Nombres en minúsculas.
  final Map<String, String> headers;
}

typedef FmTransport = Future<FmResponse> Function(FmRequest request);

class FmTrackerException implements Exception {
  const FmTrackerException(
    this.message, {
    this.status,
    this.retryAfter,
    this.transportFailure = false,
  });
  final bool transportFailure;
  final String message;
  final int? status;
  final Duration? retryAfter;
  bool get rateLimited => status == 429;
  @override
  String toString() => message;
}

enum FmSubmitStatus { ok, rateLimited, unauthorized, rejected, retry }

class FmSubmitResult {
  const FmSubmitResult(
    this.status, {
    this.retryAfter,
    this.detail,
    this.accepted = 0,
    this.results = const [],
  });
  final FmSubmitStatus status;
  final Duration? retryAfter;
  final String? detail;
  final int accepted;
  final List<String> results;
}

class DeviceGrant {
  const DeviceGrant(this.code, this.userCode, this.expiresIn, this.interval);
  final String code, userCode;
  final Duration expiresIn, interval;
}

class FmTrackerClient {
  FmTrackerClient({FmTransport? transport})
    : _transport = transport ?? _httpTransport;
  final FmTransport _transport;

  static const _timeout = Duration(seconds: 20);

  static Future<FmResponse> _httpTransport(FmRequest r) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.openUrl(r.method, r.uri).timeout(_timeout);
      request.followRedirects = false;
      r.headers.forEach(request.headers.set);
      if (r.body != null) {
        final bytes = utf8.encode(r.body!);
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(_timeout);
      final body = await utf8.decodeStream(response).timeout(_timeout);
      final headers = <String, String>{};
      response.headers.forEach(
        (name, values) => headers[name.toLowerCase()] = values.join(','),
      );
      return FmResponse(response.statusCode, body, headers);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> request(
    String path,
    String? token, {
    String method = 'GET',
    Map<String, String>? query,
    Map<String, Object>? body,
  }) async {
    final uri = Uri.https('api.femme.elisiei.cc', '/v1/$path', query);
    try {
      final response = await _transport(
        FmRequest(method, uri, {
          if (token != null) 'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          if (body != null) 'Content-Type': 'application/json',
        }, body == null ? null : jsonEncode(body)),
      ).timeout(_timeout);
      final status = response.status;
      if (status == 204) return const {};
      if (status != 200) {
        final wait = int.tryParse(response.headers['retry-after'] ?? '');
        throw FmTrackerException(
          switch (status) {
            401 when path == 'auth/login' =>
              'Contraseña de FMTracker incorrecta.',
            401 => 'Token de FMTracker no válido o revocado.',
            403 => 'El token no tiene permiso para esta operación.',
            429 =>
              'FMTracker ha limitado las solicitudes. Inténtalo más tarde.',
            _ => 'FMTracker no pudo completar la solicitud (HTTP $status).',
          },
          status: status,
          retryAfter: wait != null && wait > 0 ? Duration(seconds: wait) : null,
        );
      }
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic>) return data;
      throw const FormatException();
    } on FmTrackerException {
      rethrow;
    } on FormatException {
      throw const FmTrackerException('Respuesta no válida de FMTracker.');
    } on Object {
      // Do not forward transport errors: they may contain request headers.
      throw const FmTrackerException(
        'No se pudo conectar con FMTracker.',
        transportFailure: true,
      );
    }
  }

  Future<Map<String, dynamic>> _oauth(
    String path,
    Map<String, String> form,
  ) async {
    try {
      final response = await _transport(
        FmRequest(
          'POST',
          Uri.https('api.femme.elisiei.cc', '/oauth/$path'),
          {'Content-Type': 'application/x-www-form-urlencoded'},
          Uri(queryParameters: form).query,
        ),
      ).timeout(_timeout);
      if (response.status == 429) {
        final seconds = int.tryParse(response.headers['retry-after'] ?? '');
        throw FmTrackerException(
          'Demasiadas solicitudes. Inténtalo más tarde.',
          status: 429,
          retryAfter: seconds != null && seconds > 0
              ? Duration(seconds: seconds)
              : null,
        );
      }
      if (path == 'revoke' && response.status == 200) return const {};
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic>) {
        if (response.status == 200) return data;
        if (response.status == 400) {
          switch (data['error']) {
            case 'authorization_pending':
              return const {'pending': true};
            case 'slow_down':
              return const {'slow': true};
            case 'access_denied':
              throw const FmTrackerException('Autorización denegada.');
            case 'expired_token':
              throw const FmTrackerException('El código ha caducado.');
          }
        }
      }
      throw const FmTrackerException(
        'FMTracker rechazó la autorización. Comprueba el ID de aplicación.',
      );
    } on FmTrackerException {
      rethrow;
    } on Object {
      throw const FmTrackerException('No se pudo autorizar FMTracker.');
    }
  }

  Future<DeviceGrant> authorize(String id) async {
    final data = await _oauth('device_authorization', {
      'client_id': id,
      'scope': 'scrobble read:private',
    });
    if (data case {
      'device_code': final String code,
      'user_code': final String user,
      'verification_uri': 'https://fm.elisiei.cc/oauth/device',
      'expires_in': final int seconds,
      'interval': final int interval,
    } when code.isNotEmpty && user.isNotEmpty && seconds > 0 && interval > 0) {
      return DeviceGrant(
        code,
        user,
        Duration(seconds: seconds),
        Duration(seconds: interval),
      );
    }
    throw const FmTrackerException('Código de vinculación no válido.');
  }

  Future<String?> waitForToken(
    String id,
    DeviceGrant grant,
    bool Function() cancelled, {
    Future<void> Function(Duration) delay = Future<void>.delayed,
  }) async {
    var interval = grant.interval;
    final expires = DateTime.now().add(grant.expiresIn);
    while (DateTime.now().add(interval).isBefore(expires)) {
      await delay(interval);
      if (cancelled()) return null;
      if (!DateTime.now().isBefore(expires)) break;
      final data = await _oauth('token', {
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        'client_id': id,
        'device_code': grant.code,
      });
      if (data['pending'] == true) continue;
      if (data['slow'] == true) {
        interval += const Duration(seconds: 5);
        continue;
      }
      final token = data['access_token'];
      final scopes = data['scope'];
      if (token is String &&
          token.isNotEmpty &&
          scopes is String &&
          scopes.split(' ').toSet().containsAll({'scrobble', 'read:private'})) {
        return token;
      }
      throw const FmTrackerException('Faltan permisos de FMTracker.');
    }
    throw const FmTrackerException('El código ha caducado.');
  }

  Future<void> revoke(String token) async {
    await _oauth('revoke', {'token': token});
  }

  Future<String> username(String token) async {
    final name = (await request('me', token))['username'];
    if (name is! String || !RegExp(r'^[A-Za-z0-9_-]{2,32}$').hasMatch(name)) {
      throw const FmTrackerException(
        'FMTracker no devolvió un usuario válido.',
      );
    }
    return name;
  }

  Future<FmSubmitResult> updateNowPlaying(String token, Listen? listen) =>
      _submit(
        'now-playing',
        token,
        listen == null ? 'DELETE' : 'PUT',
        listen?.submission(nowPlaying: true),
      );

  Future<FmSubmitResult> scrobble(String token, List<Listen> listens) =>
      _submit('scrobbles', token, 'POST', {
        'scrobbles': [for (final listen in listens) listen.submission()],
      }, count: listens.length);

  Future<FmSubmitResult> _submit(
    String path,
    String token,
    String method,
    Map<String, Object>? body, {
    int? count,
  }) async {
    try {
      final data = await request(path, token, method: method, body: body);
      if (count == null) return const FmSubmitResult(FmSubmitStatus.ok);
      final results = data['results'];
      if (results is! List ||
          results.length != count ||
          !results.every(
            const {
              'accepted',
              'duplicate',
              'too_short',
              'bad_artist',
              'bad_track',
              'too_old',
              'too_new',
            }.contains,
          )) {
        throw const FmTrackerException(
          'FMTracker no confirmó todas las escuchas.',
        );
      }
      final accepted = results.where((r) => r == 'accepted').length;
      final ignored = results
          .where((r) => r != 'accepted' && r != 'duplicate')
          .length;
      return FmSubmitResult(
        FmSubmitStatus.ok,
        accepted: accepted,
        results: results.cast<String>(),
        detail: ignored == 0 ? null : 'FMTracker descartó $ignored escuchas.',
      );
    } on FmTrackerException catch (e) {
      final status = switch (e.status) {
        401 || 403 => FmSubmitStatus.unauthorized,
        429 => FmSubmitStatus.rateLimited,
        400 || 413 || 422 => FmSubmitStatus.rejected,
        _ => FmSubmitStatus.retry,
      };
      return FmSubmitResult(
        status,
        detail: e.message,
        retryAfter: e.retryAfter,
      );
    }
  }
}
