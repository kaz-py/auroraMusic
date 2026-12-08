import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/account/application/sync_service.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';

/// [SyncRemote] backed by the Aurora Worker's `/sync` cursor API.
///
/// The existing local store still decides conflicts; this adapter translates
/// tables rows to the Worker's `{kind, item_id, payload, ...}` items and keeps a
/// separate `seq` cursor per kind. It never pushes more than 200 items.
class CloudSyncRemote implements SyncRemote {
  CloudSyncRemote({
    required this.api,
    required this.preferences,
    RequestBudget? budget,
    String? deviceId,
    DateTime Function()? clock,
    this.pageSize = defaultPageSize,
  }) : budget = budget ?? RequestBudget(preferences: preferences),
       _deviceId = deviceId ?? _deviceIdFor(preferences),
       _clock = clock ?? DateTime.now;

  static const int maxBatch = 200;
  static const int defaultPageSize = 500;

  final CloudApi api;
  final SharedPreferences preferences;
  final RequestBudget budget;
  final DateTime Function() _clock;
  final String _deviceId;

  /// Worker page size; injectable for paging tests.
  final int pageSize;

  static const _kinds = {
    'user_favorites': 'favorites',
    'user_playlists': 'playlists',
    'user_history': 'history',
    'user_taste': 'taste',
    'user_vetoes': 'vetoes',
    'user_settings': 'settings',
  };

  String get _uid => api.auth.identity?.id ?? 'anonymous';

  String _cursorKey(String kind) => 'cloud.sync.seq.$_uid.$kind';

  int _cursor(String kind) => preferences.getInt(_cursorKey(kind)) ?? 0;

  void _setCursor(String kind, int value) =>
      preferences.setInt(_cursorKey(kind), value);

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

  String? _kindFor(String table) => _kinds[table];

  @override
  Future<List<Map<String, dynamic>>> pull(
    String table,
    String? since,
    int limit,
  ) async {
    final kind = _kindFor(table);
    if (kind == null) return const [];
    final rows = <Map<String, dynamic>>[];
    var cursor = _cursor(kind);
    var guard = 0;
    while (rows.length < limit && guard++ < 8) {
      budget.consume();
      final page = await api.getJson(
        '/sync',
        query: {'since': '$cursor', 'limit': '$pageSize'},
      );
      final items = (page['items'] as List?)?.whereType<Map>().toList() ?? [];
      if (items.isEmpty) break;
      var stopped = false;
      var pageLast = cursor;
      for (final raw in items) {
        final item = Map<String, dynamic>.from(raw);
        final matches = item['kind'] == kind;
        if (matches && rows.length >= limit) {
          // Do not advance past the first item that does not fit: the next pull
          // must return it.
          stopped = true;
          break;
        }
        final seq = item['seq'];
        if (seq is num && seq.toInt() > pageLast) pageLast = seq.toInt();
        if (!matches) continue;
        final row = _toRow(kind, item);
        if (row != null) rows.add(row);
      }
      _setCursor(kind, pageLast);
      if (stopped || pageLast <= cursor) break;
      cursor = pageLast;
      // A short page is the end of the Worker cursor window.
      if (items.length < pageSize) break;
    }
    return rows;
  }

  @override
  Future<List<Map<String, dynamic>>> push(
    String table,
    String conflict,
    List<Map<String, dynamic>> rows,
  ) async {
    final kind = _kindFor(table);
    if (kind == null || rows.isEmpty) return const [];
    final sent = <String, int>{};
    final items = <Map<String, dynamic>>[];
    for (final row in rows.take(maxBatch)) {
      final item = _toItem(kind, row);
      if (item == null) continue;
      items.add(item);
      final key = _keyOf(kind, row);
      if (key != null) sent[key] = item['updated_at'] as int;
    }
    if (items.isEmpty) return const [];
    budget.consume();
    await api.postJson('/sync', body: {'items': items});
    return [
      for (final entry in sent.entries)
        {
          _fieldFor(kind): kind == 'taste' ? '1' : entry.key,
          'updated_at': _iso(entry.value),
        },
    ];
  }

  Map<String, dynamic>? _toItem(String kind, Map<String, dynamic> row) {
    final key = _keyOf(kind, row);
    if (key == null) return null;
    final itemId = kind == 'taste' ? '1' : key;
    if (!RegExp(r'^[A-Za-z0-9_.:-]{1,64}$').hasMatch(itemId)) return null;
    final updated = row['updated_at'];
    final updatedAt = updated is num ? max(1, updated.toInt()) : 1;
    final deleted = row['deleted'] == true;
    return {
      'kind': kind,
      'item_id': itemId,
      'payload': _payloadFor(kind, row),
      'updated_at': updatedAt,
      'device_id': _deviceId,
      'deleted': deleted,
    };
  }

  Map<String, dynamic> _payloadFor(String kind, Map<String, dynamic> row) {
    switch (kind) {
      case 'favorites':
      case 'history':
        return {
          if (row['track'] != null) 'track': row['track'],
          if (row['played_at'] != null) 'played_at': row['played_at'],
        };
      case 'playlists':
        return {
          if (row['name'] != null) 'name': row['name'],
          if (row['tracks'] != null) 'tracks': row['tracks'],
        };
      case 'taste':
        return {if (row['profile'] != null) 'profile': row['profile']};
      default:
        final payload = <String, dynamic>{};
        for (final entry in row.entries) {
          if (const {
            'id',
            'track_id',
            'item_id',
            'updated_at',
            'device_id',
            'deleted',
          }.contains(entry.key)) {
            continue;
          }
          payload[entry.key] = entry.value;
        }
        return payload;
    }
  }

  String? _keyOf(String kind, Map<String, dynamic> row) {
    switch (kind) {
      case 'favorites':
      case 'history':
        final value = row['track_id'];
        return value is String ? value : null;
      case 'playlists':
        final value = row['id'];
        return value is String ? value : null;
      case 'taste':
        return '1';
      default:
        final value = row['item_id'] ?? row['id'];
        return value is String ? value : null;
    }
  }

  String _fieldFor(String kind) => switch (kind) {
    'favorites' || 'history' => 'track_id',
    'playlists' => 'id',
    'taste' => 'user_id',
    _ => 'item_id',
  };

  Map<String, dynamic>? _toRow(String kind, Map<String, dynamic> item) {
    final id = item['item_id'];
    if (id is! String) return null;
    final deleted = item['deleted'] == true;
    final payload = item['payload'];
    final map = payload is Map
        ? Map<String, dynamic>.from(payload)
        : <String, dynamic>{};
    final updated = item['updated_at'];
    final updatedAt = updated is num
        ? updated.toInt()
        : _clock().millisecondsSinceEpoch;
    final base = <String, dynamic>{
      'updated_at': _iso(updatedAt),
      'deleted': deleted,
      'device_id': item['device_id'] ?? '',
    };
    switch (kind) {
      case 'favorites':
        return {
          ...base,
          'track_id': id,
          'track': map['track'] ?? {'id': id},
        };
      case 'playlists':
        return {...base, ...map, 'id': id};
      case 'history':
        return {...base, ...map, 'track_id': id};
      case 'taste':
        return {...base, ...map, 'user_id': '1'};
      default:
        return {...base, ...map, 'item_id': id};
    }
  }

  static String _iso(int millis) => DateTime.fromMillisecondsSinceEpoch(
    millis,
    isUtc: true,
  ).toIso8601String();

  /// Debug helper: current cursor for a kind (also used by tests).
  int cursorFor(String kind) => _cursor(kind);

  /// The raw JSON encoded payload is needed by nothing else; kept private.
  static Map<String, dynamic>? decode(String text) {
    try {
      final value = jsonDecode(text);
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }
}
