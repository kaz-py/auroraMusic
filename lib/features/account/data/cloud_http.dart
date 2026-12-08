import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One HTTP response from the cloud (body kept as text so callers can decide).
class CloudHttpResponse {
  const CloudHttpResponse(
    this.statusCode,
    this.body, {
    this.headers = const {},
  });

  final int statusCode;
  final String body;
  final Map<String, String> headers;

  bool get ok => statusCode >= 200 && statusCode < 300;

  /// Best-effort JSON object (null when the body is not a JSON object).
  Map<String, dynamic>? get json {
    try {
      final value = jsonDecode(body);
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }
}

/// HTTP transport used by the OAuth client and the authenticated cloud API.
/// Tests inject a fake; production uses [IoCloudHttpTransport].
abstract class CloudHttpTransport {
  Future<CloudHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    Duration timeout = const Duration(seconds: 20),
  });
}

/// Small [HttpClient]-based transport. Redirects are not followed: the OAuth
/// and Worker endpoints must not move credentials to another host.
class IoCloudHttpTransport implements CloudHttpTransport {
  const IoCloudHttpTransport();

  @override
  Future<CloudHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, url).timeout(timeout);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      if (body != null) {
        // Keep an explicit form content type: Discord's token endpoint accepts
        // only `application/x-www-form-urlencoded`.
        final hasContentType = headers.keys.any(
          (name) => name.toLowerCase() == 'content-type',
        );
        if (!hasContentType) request.headers.contentType = ContentType.json;
        request.headers.contentLength = utf8.encode(body).length;
        request.write(body);
      }
      final response = await request.close().timeout(timeout);
      final text = await utf8.decoder.bind(response).join().timeout(timeout);
      final out = <String, String>{};
      response.headers.forEach((name, values) {
        if (values.isNotEmpty) out[name.toLowerCase()] = values.join(',');
      });
      return CloudHttpResponse(response.statusCode, text, headers: out);
    } finally {
      client.close(force: true);
    }
  }
}
