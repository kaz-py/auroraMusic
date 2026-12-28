import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One HTTP response from the cloud. [body] is the UTF-8 text used by JSON
/// routes; [bodyBytes] keeps the exact bytes for gzip snapshots.
class CloudHttpResponse {
  const CloudHttpResponse(
    this.statusCode,
    this.body, {
    this.headers = const {},
    this.bodyBytes,
  });

  final int statusCode;
  final String body;
  final Map<String, String> headers;
  final Uint8List? bodyBytes;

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

  /// Binary variant used by the gzip snapshot endpoints. Fakes that never
  /// upload snapshots may keep the default (which reports the gap clearly).
  Future<CloudHttpResponse> sendBytes(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    required List<int> body,
    Duration timeout = const Duration(seconds: 20),
  }) => throw UnsupportedError('binary HTTP body not supported');
}

/// Small [HttpClient]-based transport. Redirects are not followed: the OAuth
/// and Worker endpoints must not move credentials to another host.
class IoCloudHttpTransport implements CloudHttpTransport {
  const IoCloudHttpTransport({this.maxResponseBytes});

  final int? maxResponseBytes;

  @override
  Future<CloudHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    Duration timeout = const Duration(seconds: 20),
  }) => _send(method, url, headers: headers, body: body, timeout: timeout);

  @override
  Future<CloudHttpResponse> sendBytes(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    required List<int> body,
    Duration timeout = const Duration(seconds: 20),
  }) => _send(method, url, headers: headers, bodyBytes: body, timeout: timeout);

  Future<CloudHttpResponse> _send(
    String method,
    Uri url, {
    required Map<String, String> headers,
    String? body,
    List<int>? bodyBytes,
    required Duration timeout,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, url).timeout(timeout);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      final bytes = bodyBytes ?? (body == null ? null : utf8.encode(body));
      if (bytes != null) {
        // Keep an explicit form content type: Discord's token endpoint accepts
        // only `application/x-www-form-urlencoded`.
        final hasContentType = headers.keys.any(
          (name) => name.toLowerCase() == 'content-type',
        );
        if (!hasContentType) request.headers.contentType = ContentType.json;
        request.headers.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(timeout);
      final out = <String, String>{};
      response.headers.forEach((name, values) {
        if (values.isNotEmpty) out[name.toLowerCase()] = values.join(',');
      });
      final chunks = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        if (maxResponseBytes != null &&
            chunks.length + chunk.length > maxResponseBytes!) {
          throw const HttpException('Response size limit exceeded.');
        }
        chunks.add(chunk);
      }
      final responseBytes = chunks.takeBytes();
      final text = utf8.decode(responseBytes, allowMalformed: true);
      return CloudHttpResponse(
        response.statusCode,
        text,
        headers: out,
        bodyBytes: responseBytes,
      );
    } finally {
      client.close(force: true);
    }
  }
}
