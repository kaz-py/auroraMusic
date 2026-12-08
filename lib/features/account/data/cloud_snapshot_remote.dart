import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/snapshot_budget.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';

/// [SnapshotRemote] backed by `GET/PUT /v1/sync/snapshot`.
///
/// The server stores one gzip file per user. ETag carries the version, so a
/// cached client gets a 304 without downloading the body again.
class CloudSnapshotRemote implements SnapshotRemote {
  CloudSnapshotRemote({
    required this.api,
    required this.preferences,
    SnapshotBudget? budget,
    String? deviceId,
    DateTime Function()? clock,
  }) : budget = budget ?? SnapshotBudget(preferences: preferences),
       deviceId = deviceId ?? _deviceIdFor(preferences),
       _clock = clock ?? DateTime.now;

  static const String path = '/v1/sync/snapshot';

  final CloudApi api;
  final SharedPreferences preferences;
  final SnapshotBudget budget;
  final String deviceId;
  final DateTime Function() _clock;

  @override
  bool get paused => budget.paused;

  @override
  Future<SnapshotDownload> download({int? knownVersion}) async {
    budget.consumeDownload();
    final response = await api.sendRaw(
      'GET',
      path,
      headers: {if (knownVersion != null) 'If-None-Match': '$knownVersion'},
    );
    if (response.statusCode == 304) {
      final version = _headerVersion(response) ?? knownVersion ?? 0;
      return SnapshotNotModified(version);
    }
    if (response.statusCode == 204) return const SnapshotMissing();
    if (!response.ok) throw _failure(response);
    final version = _headerVersion(response) ?? _bodyVersion(response) ?? 0;
    final bytes = response.bodyBytes;
    if (bytes == null) {
      throw const CloudApiException('invalid_snapshot', 200);
    }
    Map<String, SnapshotItem>? items;
    try {
      final decoded = jsonDecode(utf8.decode(gzip.decode(bytes)));
      items = decodeSnapshotDocument(decoded);
    } on FormatException {
      items = null;
    }
    if (items == null) {
      throw const CloudApiException('invalid_snapshot', 200);
    }
    return SnapshotContent(version, items);
  }

  @override
  Future<int> upload({
    required int expectedVersion,
    required Map<String, SnapshotItem> items,
  }) async {
    budget.consumeUpload();
    final payload = gzip.encode(
      utf8.encode(jsonEncode(encodeSnapshotDocument(items))),
    );
    final response = await api.sendRaw(
      'PUT',
      path,
      headers: {
        'If-Match': '$expectedVersion',
        'Content-Type': 'application/gzip',
        'X-Device-Id': deviceId,
      },
      bodyBytes: payload,
    );
    if (response.statusCode == 412) {
      throw SnapshotConflict(
        _bodyVersion(response) ?? _headerVersion(response) ?? 0,
      );
    }
    if (!response.ok) throw _failure(response);
    return _bodyVersion(response) ??
        _headerVersion(response) ??
        expectedVersion + 1;
  }

  static int? _headerVersion(CloudHttpResponse response) {
    for (final name in const ['x-snapshot-version', 'etag']) {
      final raw = response.headers[name];
      if (raw == null) continue;
      final cleaned = raw
          .trim()
          .replaceFirst(RegExp(r'^W/'), '')
          .replaceAll('"', '');
      final value = int.tryParse(cleaned);
      if (value != null) return value;
    }
    return null;
  }

  static int? _bodyVersion(CloudHttpResponse response) {
    final body = response.json;
    final value = body?['version'];
    return value is num ? value.toInt() : null;
  }

  static CloudApiException _failure(CloudHttpResponse response) {
    final code = response.json?['error'];
    final text = code is String ? code : 'snapshot_failed';
    final message = switch (response.statusCode) {
      413 => 'La instantánea es demasiado grande.',
      429 => 'Sincronización en pausa hasta mañana',
      401 => 'La sesión caducó. Vuelve a iniciar sesión.',
      _ => 'No se pudo sincronizar. Inténtalo de nuevo.',
    };
    return CloudApiException(text, response.statusCode, message: message);
  }

  static String _deviceIdFor(SharedPreferences preferences) {
    final saved = preferences.getString('cloud.deviceId');
    if (saved != null && saved.isNotEmpty) return saved;
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    preferences.setString('cloud.deviceId', id);
    return id;
  }

  /// Kept for tests and support tooling: the timestamp of the last sync.
  DateTime now() => _clock();
}
