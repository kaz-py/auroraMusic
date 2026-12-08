import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';

/// One HTTP request captured by [FakeCloudHttp].
class FakeCloudCall {
  FakeCloudCall(
    this.method,
    this.url,
    this.headers,
    this.body, {
    this.bodyBytes,
  });
  final String method;
  final Uri url;
  final Map<String, String> headers;
  final String? body;
  final Uint8List? bodyBytes;

  Map<String, dynamic>? get json {
    try {
      final value = jsonDecode(body ?? '');
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }
}

/// Transport with a programmable handler; records every request.
class FakeCloudHttp implements CloudHttpTransport {
  final calls = <FakeCloudCall>[];
  Future<CloudHttpResponse> Function(FakeCloudCall call)? handler;

  @override
  Future<CloudHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    Duration timeout = const Duration(seconds: 20),
  }) {
    final call = FakeCloudCall(method, url, headers, body);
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
  }) {
    final bytes = Uint8List.fromList(body);
    final call = FakeCloudCall(
      method,
      url,
      headers,
      utf8.decode(bytes, allowMalformed: true),
      bodyBytes: bytes,
    );
    calls.add(call);
    final resolved = handler;
    if (resolved == null) throw StateError('unexpected $method $url');
    return resolved(call);
  }
}

/// AuthService double used by the cloud account/UI tests.
class FakeAuthService implements AuthService {
  FakeAuthService({CloudIdentity? identity, this.access = 'access-token'})
    : _identity = identity;

  final _changes = StreamController<void>.broadcast();
  CloudIdentity? _identity;
  String access;
  @override
  bool signedIn = true;
  int signIns = 0;
  int signOuts = 0;
  Future<void> Function()? onSignIn;

  @override
  bool get available => true;
  @override
  String? get unavailableReason => null;
  @override
  CloudIdentity? get identity => _identity;
  @override
  Stream<void> get changes => _changes.stream;

  set identity(CloudIdentity? value) => _identity = value;

  void notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  Future<void> init() async {}

  @override
  Future<void> signIn() async {
    signIns++;
    await onSignIn?.call();
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    signedIn = false;
    _identity = null;
    notify();
  }

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async => access;

  @override
  Future<void> dispose() async {
    await _changes.close();
  }
}
