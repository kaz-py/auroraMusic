import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';

/// Cloud API failure with the Worker error code and HTTP status.
class CloudApiException implements Exception {
  const CloudApiException(
    this.code,
    this.statusCode, {
    this.retryAfter,
    this.message,
  });

  final String code;
  final int statusCode;
  final Duration? retryAfter;
  final String? message;

  bool get unauthorized => statusCode == 401;
  bool get profileRequired => code == 'profile_required';
  bool get rateLimited => statusCode == 429 || code == 'limit';

  @override
  String toString() => message ?? 'cloud_error:$code';
}

/// Authenticated JSON client for the Aurora Worker.
///
/// It adds the Aurora session access token, refreshes it once on `401` and turns HTTP
/// errors into [CloudApiException] without logging tokens or bodies.
class CloudApi {
  CloudApi({required this.config, required this.auth, CloudHttpTransport? http})
    : http = http ?? const IoCloudHttpTransport();

  final CloudConfig config;
  final AuthService auth;
  final CloudHttpTransport http;

  Uri uri(String path, [Map<String, String>? query]) {
    final base = config.cloudUrl;
    final normalized = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$base$normalized');
    return query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
  }) => sendJson('GET', path, query: query);

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? body,
    Map<String, String>? query,
  }) => sendJson('POST', path, body: body, query: query);

  Future<Map<String, dynamic>> putJson(
    String path, {
    Object? body,
    Map<String, String>? query,
  }) => sendJson('PUT', path, body: body, query: query);

  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Map<String, String>? query,
  }) => sendJson('DELETE', path, query: query);

  /// Authenticated raw request. Unlike [sendJson], the response is returned
  /// as-is so callers can handle 304/412 and gzip bytes themselves.
  Future<CloudHttpResponse> sendRaw(
    String method,
    String path, {
    Map<String, String>? headers,
    List<int>? bodyBytes,
    Map<String, String>? query,
  }) async {
    var token = await _token(force: false);
    var response = await _sendRaw(
      method,
      path,
      token,
      headers,
      bodyBytes,
      query,
    );
    if (response.statusCode == 401) {
      token = await _token(force: true);
      response = await _sendRaw(method, path, token, headers, bodyBytes, query);
    }
    return response;
  }

  Future<CloudHttpResponse> _sendRaw(
    String method,
    String path,
    String token,
    Map<String, String>? headers,
    List<int>? bodyBytes,
    Map<String, String>? query,
  ) async {
    try {
      final merged = <String, String>{
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        ...?headers,
      };
      if (bodyBytes != null) {
        return await http.sendBytes(
          method,
          uri(path, query),
          headers: merged,
          body: bodyBytes,
        );
      }
      return await http.send(method, uri(path, query), headers: merged);
    } on SocketException {
      throw const CloudApiException('network', 0);
    } on TimeoutException {
      throw const CloudApiException('timeout', 0);
    }
  }

  Future<Map<String, dynamic>> sendJson(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
  }) async {
    var token = await _token(force: false);
    var response = await _send(method, path, token, body, query);
    if (response.statusCode == 401) {
      token = await _token(force: true);
      response = await _send(method, path, token, body, query);
    }
    final json = response.json;
    if (response.ok) return json ?? const {};
    final code = json?['error'] is String ? json!['error'] as String : 'error';
    throw CloudApiException(
      code,
      response.statusCode,
      retryAfter: _retryAfter(response),
      message: _messageFor(code, response.statusCode),
    );
  }

  Future<String> _token({required bool force}) async {
    final token = await auth.accessToken(forceRefresh: force);
    if (token == null || token.isEmpty) {
      throw const CloudApiException('unauthenticated', 401);
    }
    return token;
  }

  Future<CloudHttpResponse> _send(
    String method,
    String path,
    String token,
    Object? body,
    Map<String, String>? query,
  ) async {
    try {
      return await http.send(
        method,
        uri(path, query),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          if (body != null) 'Content-Type': 'application/json',
        },
        body: body == null ? null : jsonEncode(body),
      );
    } on SocketException {
      throw const CloudApiException('network', 0);
    } on TimeoutException {
      throw const CloudApiException('timeout', 0);
    }
  }

  static Duration? _retryAfter(CloudHttpResponse response) {
    final raw = response.headers['retry-after'];
    final seconds = raw == null ? null : int.tryParse(raw.trim());
    return seconds == null ? null : Duration(seconds: seconds.clamp(1, 3600));
  }

  static String _messageFor(String code, int status) {
    if (status == 0) return 'Sin conexión con el servidor.';
    return switch (code) {
      'profile_required' => 'Falta el perfil de tu cuenta.',
      'not_friends' => 'Solo puedes hacer eso con tus amigos.',
      'request_exists' => 'Ya hay una solicitud con esa persona.',
      'user_not_found' => 'No existe ese usuario.',
      'cannot_friend_self' => 'No puedes añadirte a ti mismo.',
      'username_taken' => 'Ese nombre de usuario ya está en uso.',
      'limit' => 'Demasiadas peticiones. Inténtalo más tarde.',
      'unauthorized' => 'La sesión caducó. Vuelve a iniciar sesión.',
      _ => 'No se pudo completar la operación.',
    };
  }
}
