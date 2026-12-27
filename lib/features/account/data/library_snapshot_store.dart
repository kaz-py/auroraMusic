import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/data/sync_store.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';
import 'package:aurora_music/features/library/data/library_database.dart';

part 'listen_store.dart';

/// Reads DJ vetoes as snapshot items and applies merged vetoes back locally.
typedef SnapshotVetoReader = List<Map<String, Object?>> Function();
typedef SnapshotVetoApplier =
    Future<void> Function(List<SnapshotItem> vetoItems);

/// Local side of the snapshot sync: reuses `sync_meta` for library change
/// tracking and keeps small per-user metadata for DJ vetoes and settings.
class LibrarySnapshotStore implements SnapshotLocalStore {
  LibrarySnapshotStore({
    required this.database,
    required this.preferences,
    this.vetoRows,
    this.applyVetoes,
    String? deviceId,
    DateTime Function()? clock,
  }) : deviceId = deviceId ?? cloudDeviceId(preferences),
       _clock = clock ?? DateTime.now;

  static const List<String> mainKinds = [
    'favorites',
    'playlists',
    'history',
    'taste',
  ];

  final LibraryDatabase database;
  final SharedPreferences preferences;
  final SnapshotVetoReader? vetoRows;
  final SnapshotVetoApplier? applyVetoes;
  final String deviceId;
  final DateTime Function() _clock;

  String _extrasKey(String uid, String kind) => 'sync.snapshot.$kind.$uid';
  String get _lastUserKey => 'sync.lastUser';

  @override
  Future<LocalSnapshot> read(String uid) async {
    if (preferences.getString(_lastUserKey) != uid) {
      await database.markAllSyncDirty();
    }
    await database.seedSyncMeta();
    final items = <String, SnapshotItem>{};
    var dirty = false;
    for (final kind in mainKinds) {
      // The shared recents list includes anonymous, LAN and other accounts.
      if (kind == 'history') continue;
      final meta = await database.readSyncMeta(kind);
      for (final entry in meta.entries) {
        final row = await database.buildSyncRow(
          kind,
          entry.key,
          entry.value.deleted,
        );
        if (row == null && !entry.value.deleted) continue;
        final payload = _payloadFromRow(kind, row, entry.value.deleted);
        if (payload == null) continue;
        final item = SnapshotItem(
          kind: kind,
          id: entry.key,
          payload: payload,
          updatedAt: max(1, entry.value.updatedAt),
          deviceId: deviceId,
          deleted: entry.value.deleted,
        );
        items[item.key] = item;
        dirty |= entry.value.dirty;
      }
    }
    dirty |= _readVetoes(uid, items);
    for (final item in _readStored(uid, 'settings').values) {
      items[item.key] = item;
    }
    final revision = database.listensRevision.value;
    _exportListens(database, uid, items);
    return LocalSnapshot(
      items: items,
      dirty:
          dirty ||
          _total(items) != (preferences.getInt('sync.plays.$uid') ?? 0),
      revision: () => database.listensRevision.value - revision,
    );
  }

  @override
  Future<bool> apply(
    String uid,
    LocalSnapshot local,
    Map<String, SnapshotItem> merged,
  ) async {
    var changed = false;
    if (!_sameKind(local.items, merged, 'listens') ||
        !_sameKind(local.items, merged, 'listenTracks')) {
      _importListens(database, uid, merged);
      changed = true;
    }
    for (final item in merged.values) {
      if (!mainKinds.contains(item.kind)) continue;
      final previous = local.items[item.key];
      if (previous == null || !previous.sameAs(item)) {
        final row = _rowFromItem(item);
        if (row != null) {
          if (await database.applyRemoteRow(item.kind, row)) changed = true;
        }
      }
      await database.setSyncMeta(
        item.kind,
        item.id,
        item.updatedAt,
        item.deleted,
      );
    }
    final vetoItems = [
      for (final item in merged.values)
        if (item.kind == 'vetoes') item,
    ];
    if (!_sameKind(local.items, merged, 'vetoes')) {
      changed = true;
      await applyVetoes?.call(vetoItems);
    }
    await _saveExtras(uid, 'vetoes', vetoItems);
    await _saveExtras(uid, 'settings', [
      for (final item in merged.values)
        if (item.kind == 'settings') item,
    ]);
    final plays = _total(merged);
    if (plays > 0) await preferences.setInt('sync.plays.$uid', plays);
    await preferences.setString(_lastUserKey, uid);
    return changed;
  }

  bool _sameKind(
    Map<String, SnapshotItem> local,
    Map<String, SnapshotItem> merged,
    String kind,
  ) {
    final before = <String, SnapshotItem>{
      for (final entry in local.entries)
        if (entry.value.kind == kind) entry.key: entry.value,
    };
    final after = <String, SnapshotItem>{
      for (final entry in merged.entries)
        if (entry.value.kind == kind) entry.key: entry.value,
    };
    return snapshotItemsEqual(before, after);
  }

  Map<String, Object?>? _payloadFromRow(
    String kind,
    Map<String, dynamic>? row,
    bool deleted,
  ) {
    if (deleted) return const {};
    if (row == null) return null;
    switch (kind) {
      case 'favorites':
        final track = row['track'];
        return track is Map ? {'track': track} : null;
      case 'playlists':
        return {
          'name': row['name'] ?? '-',
          'tracks': row['tracks'] ?? const <Object>[],
          'description': ?row['description'],
          'origin': ?row['origin'],
        };
      case 'history':
        final track = row['track'];
        if (track is! Map) return null;
        return {
          'track': track,
          if (row['played_at'] != null) 'played_at': row['played_at'],
        };
      case 'taste':
        final profile = row['profile'];
        return profile is Map ? {'profile': profile} : null;
    }
    return null;
  }

  Map<String, dynamic>? _rowFromItem(SnapshotItem item) {
    final payload = Map<String, dynamic>.from(item.payload);
    switch (item.kind) {
      case 'favorites':
        return {
          'track_id': item.id,
          'track': payload['track'] ?? {'id': item.id},
          'deleted': item.deleted,
        };
      case 'playlists':
        return {...payload, 'id': item.id, 'deleted': item.deleted};
      case 'history':
        if (item.deleted) return null;
        return {...payload, 'track_id': item.id, 'deleted': false};
      case 'taste':
        if (item.deleted || payload['profile'] is! Map) return null;
        return {'profile': payload['profile']};
    }
    return null;
  }

  /// DJ vetoes changed since the last upload of [uid].
  int pendingVetoes(String uid) {
    final stored = _readStored(uid, 'vetoes');
    final items = <String, SnapshotItem>{};
    _readVetoes(uid, items);
    return items.values.where((item) {
      final old = stored[item.key];
      return old == null || !item.sameAs(old);
    }).length;
  }

  bool _readVetoes(String uid, Map<String, SnapshotItem> items) {
    final stored = _readStored(uid, 'vetoes');
    final reader = vetoRows;
    if (reader == null) {
      items.addAll(stored);
      return false;
    }
    final now = _clock().millisecondsSinceEpoch;
    var dirty = false;
    final current = <String, SnapshotItem>{};
    for (final row in reader()) {
      final id = _vetoId(row);
      if (id == null) continue;
      final payload = Map<String, Object?>.from(row)..remove('kind');
      final item = SnapshotItem(
        kind: 'vetoes',
        id: id,
        payload: payload,
        updatedAt: now,
        deviceId: deviceId,
        deleted: false,
      );
      current[item.key] = item;
    }
    for (final entry in current.entries) {
      final old = stored[entry.key];
      if (old == null ||
          old.deleted ||
          !snapshotValueEquals(old.payload, entry.value.payload)) {
        items[entry.key] = entry.value;
        dirty = true;
      } else {
        items[entry.key] = old;
      }
    }
    for (final entry in stored.entries) {
      if (current.containsKey(entry.key)) continue;
      if (entry.value.deleted) {
        if (now - entry.value.updatedAt <= snapshotRetentionMs) {
          items[entry.key] = entry.value;
        }
      } else {
        final tombstone = SnapshotItem(
          kind: 'vetoes',
          id: entry.value.id,
          payload: const {},
          updatedAt: now,
          deviceId: deviceId,
          deleted: true,
        );
        items[tombstone.key] = tombstone;
        dirty = true;
      }
    }
    return dirty;
  }

  Map<String, SnapshotItem> _readStored(String uid, String kind) {
    final raw = preferences.getString(_extrasKey(uid, kind));
    if (raw == null) return const {};
    try {
      final decoded = decodeSnapshotDocument(jsonDecode(raw));
      if (decoded == null) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.value.kind == kind) entry.key: entry.value,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _saveExtras(
    String uid,
    String kind,
    List<SnapshotItem> items,
  ) async {
    if (items.isEmpty) {
      await preferences.remove(_extrasKey(uid, kind));
      return;
    }
    await preferences.setString(
      _extrasKey(uid, kind),
      jsonEncode(
        encodeSnapshotDocument({for (final item in items) item.key: item}),
      ),
    );
  }

  static String? _vetoId(Map<String, Object?> row) {
    final type = row['type'];
    if (type == 'track') {
      final id = row['track_id'];
      return id is String && id.isNotEmpty ? 'track:$id' : null;
    }
    if (type == 'artist') {
      final artist = row['artist'];
      if (artist is! String || artist.trim().isEmpty) return null;
      return 'artist:${artist.trim().toLowerCase()}';
    }
    return null;
  }
}

String cloudDeviceId(SharedPreferences preferences) {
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
