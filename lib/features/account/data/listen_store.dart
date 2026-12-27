part of 'library_snapshot_store.dart';

int _total(Map<String, SnapshotItem> items) {
  var total = 0;
  for (final item in items.values.where((i) => i.kind == 'listens')) {
    for (final row in item.payload['counts'] as List) {
      total += row[1] as int;
    }
  }
  return total;
}

Map<String, Object?> _sharedTrack(Map track) => {
  for (final key in const [
    'id',
    'title',
    'artist',
    'durationMs',
    'album',
    'genres',
    'spotifyUri',
  ])
    if (track[key] != null) key: track[key],
  for (final key in const ['pageUrl', 'artworkUrl'])
    if (track[key] case String url when _publicUrl(url)) key: url,
};

bool _publicUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !uri.queryParameters.keys.any(
        (key) => RegExp(
          'token|signature|auth|key|cookie',
          caseSensitive: false,
        ).hasMatch(key),
      );
}

void _exportListens(
  LibraryDatabase db,
  String uid,
  Map<String, SnapshotItem> items,
) {
  if (uid.isEmpty) return;
  final data = jsonDecode(db.engine.exportListens(scope: uid)) as Map;
  final tracks = data['tracks'] as Map;
  final counts = <String, List<List>>{};
  final events = <String, List<List>>{};
  for (final row in data['counts'] as List) {
    final device = row[0] as String;
    final id = row[1] as String;
    final ms = row[3] as int;
    (counts[device] ??= []).add(row.sublist(1) as List);
    final item = SnapshotItem(
      kind: 'history',
      id: id,
      deviceId: device,
      deleted: false,
      updatedAt: max(1, ms),
      payload: {
        'track': _sharedTrack(tracks[id] as Map),
        'played_at': DateTime.fromMillisecondsSinceEpoch(
          ms,
          isUtc: true,
        ).toIso8601String(),
      },
    );
    items[item.key] = winningItem(items[item.key], item)!;
  }
  for (final row in data['events'] as List) {
    (events[row[0] as String] ??= []).add(row.sublist(1) as List);
  }
  for (final device in counts.keys) {
    items['listens:$device'] = SnapshotItem(
      kind: 'listens',
      id: device,
      deviceId: device,
      deleted: false,
      updatedAt: counts[device]!.fold<int>(
        1,
        (t, row) => max(t, row[2] as int),
      ),
      payload: {'counts': counts[device], 'events': events[device] ?? []},
    );
  }
}

void _importListens(
  LibraryDatabase db,
  String uid,
  Map<String, SnapshotItem> items,
) {
  final counts = <List>[];
  final events = <List>[];
  final tracks = <String, Object?>{};
  for (final item in items.values.where((i) => i.kind == 'listens')) {
    for (final row in item.payload['counts'] as List) {
      counts.add([item.id, ...row as List]);
      final id = row[0] as String;
      tracks[id] = _sharedTrack(
        (items['history:$id']?.payload['track'] ??
                items['listenTracks:tracks']?.payload[id])
            as Map,
      );
    }
    for (final row in item.payload['events'] as List) {
      events.add([item.id, ...row as List]);
    }
  }
  if (counts.isEmpty) return;
  db.engine.importListens(
    scope: uid,
    data: jsonEncode({'counts': counts, 'events': events, 'tracks': tracks}),
  );
  db.listensRevision.value++;
}
