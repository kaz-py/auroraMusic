part 'listen_snapshot.dart';

/// One item inside a cloud snapshot. The server stores the gzip bytes as an
/// opaque blob; all validation and merging happens here on the client.
class SnapshotItem {
  const SnapshotItem({
    required this.kind,
    required this.id,
    required this.payload,
    required this.updatedAt,
    required this.deviceId,
    required this.deleted,
  });

  final String kind;
  final String id;
  final Map<String, Object?> payload;
  final int updatedAt;
  final String deviceId;
  final bool deleted;

  String get key => '$kind:$id';

  Map<String, Object?> toJson() => {
    'kind': kind,
    'id': id,
    'payload': payload,
    'updatedAt': updatedAt,
    'deviceId': deviceId,
    'deleted': deleted,
  };

  static SnapshotItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind'];
    final id = raw['id'];
    final updatedAt = raw['updatedAt'];
    final deviceId = raw['deviceId'];
    final deleted = raw['deleted'];
    if (kind is! String || kind.isEmpty) return null;
    if (id is! String || id.isEmpty) return null;
    if (updatedAt is! num || updatedAt < 1) return null;
    if (deviceId is! String || deviceId.isEmpty) return null;
    if (deleted is! bool) return null;
    final payload = raw['payload'];
    return SnapshotItem(
      kind: kind,
      id: id,
      payload: payload is Map
          ? Map<String, Object?>.from(payload)
          : const <String, Object?>{},
      updatedAt: updatedAt.toInt(),
      deviceId: deviceId,
      deleted: deleted,
    );
  }

  bool sameAs(SnapshotItem other) =>
      kind == other.kind &&
      id == other.id &&
      updatedAt == other.updatedAt &&
      deviceId == other.deviceId &&
      deleted == other.deleted &&
      snapshotValueEquals(payload, other.payload);
}

/// Wire format tag. Bumping it makes old clients ignore new snapshots.
const snapshotFormat = 1;

/// Tombstones are uploaded for this long, then dropped during a merge.
const snapshotRetentionMs = 90 * 24 * 60 * 60 * 1000;

/// History keeps only the newest entries, as the previous per-item API did.
const snapshotHistoryLimit = 500;

/// Builds the JSON object that goes (gzip-compressed) to the server.
Map<String, Object?> encodeSnapshotDocument(
  Map<String, SnapshotItem> items,
) => {
  'format': snapshotFormat,
  'items': {for (final entry in items.entries) entry.key: entry.value.toJson()},
};

/// Parses and validates a snapshot JSON object. Invalid items are ignored;
/// a wrong format returns null so the caller can keep the local data.
Map<String, SnapshotItem>? decodeSnapshotDocument(Object? raw) {
  if (raw is! Map) return null;
  if (raw['format'] != snapshotFormat) return null;
  final rawItems = raw['items'];
  if (rawItems is! Map) return null;
  final items = <String, SnapshotItem>{};
  for (final entry in rawItems.entries) {
    final key = entry.key;
    if (key is! String) continue;
    final item = SnapshotItem.fromJson(entry.value);
    final rawItem = entry.value;
    if (key.startsWith('listens:') ||
        key.startsWith('listenTracks:') ||
        rawItem is Map &&
            const {'listens', 'listenTracks'}.contains(rawItem['kind'])) {
      if (item == null || key != item.key) return null;
    }
    if (item == null) continue;
    items[item.key] = item;
  }
  try {
    _Listens().add(items);
  } on FormatException {
    return null;
  }
  return items;
}

/// Last-write-wins by `updatedAt`, then by `deviceId` on a tie.
SnapshotItem? winningItem(SnapshotItem? local, SnapshotItem? remote) {
  if (local == null) return remote;
  if (remote == null) return local;
  if (remote.updatedAt > local.updatedAt) return remote;
  if (remote.updatedAt < local.updatedAt) return local;
  return remote.deviceId.compareTo(local.deviceId) > 0 ? remote : local;
}

/// Merges remote items into local ones and applies retention/trim rules.
Map<String, SnapshotItem> mergeSnapshotItems(
  Map<String, SnapshotItem> local,
  Map<String, SnapshotItem>? remote, {
  required int now,
  int historyLimit = snapshotHistoryLimit,
}) {
  final merged = <String, SnapshotItem>{...local};
  if (remote != null) {
    for (final entry in remote.entries) {
      final winner = winningItem(merged[entry.key], entry.value);
      if (winner != null) merged[entry.key] = winner;
    }
  }
  merged.removeWhere(
    (_, item) => item.deleted && now - item.updatedAt > snapshotRetentionMs,
  );
  final history = [
    for (final item in merged.values)
      if (item.kind == 'history') item,
  ];
  if (history.length > historyLimit) {
    history.sort((a, b) {
      final byTime = b.updatedAt.compareTo(a.updatedAt);
      return byTime != 0 ? byTime : b.key.compareTo(a.key);
    });
    for (final item in history.skip(historyLimit)) {
      merged.remove(item.key);
    }
  }
  final listens = _Listens()..add(local);
  if (remote != null) listens.add(remote);
  listens.write(merged);
  return merged;
}

/// True when both maps contain exactly the same items and payloads.
bool snapshotItemsEqual(
  Map<String, SnapshotItem> a,
  Map<String, SnapshotItem> b,
) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    final other = b[entry.key];
    if (other == null || !entry.value.sameAs(other)) return false;
  }
  return true;
}

/// Deep equality for JSON-like snapshot payloads.
bool snapshotValueEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!snapshotValueEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!snapshotValueEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
