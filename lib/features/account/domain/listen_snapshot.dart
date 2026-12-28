part of 'snapshot.dart';

typedef _Count = ({int plays, int last});
typedef _Event = (String, String, int);

void _require(bool valid) {
  if (!valid) throw const FormatException('Invalid listening history');
}

bool _id(Object? value) => value is String && value.trim().isNotEmpty;

class _Listens {
  final counts = <String, Map<String, _Count>>{};
  final events = <_Event, int>{};
  final tracks = <String, Map>{};
  final latest = <String, (int, String)>{};

  void add(Map<String, SnapshotItem> items) {
    final extra = items['listenTracks:tracks']?.payload;
    final referenced = <String>{};
    for (final entry in items.entries) {
      final item = entry.value;
      if (item.kind != 'listens' && item.kind != 'listenTracks') continue;
      _require(entry.key == item.key && !item.deleted && _id(item.id));
      if (item.kind == 'listenTracks') {
        _require(item.id == 'tracks' && item.payload.isNotEmpty);
        continue;
      }
      final device = item.id;
      final rows = item.payload['counts'];
      final recent = item.payload['events'];
      _require(
        device == item.deviceId &&
            rows is List &&
            rows.isNotEmpty &&
            recent is List &&
            item.payload.length == 2,
      );
      final byId = counts.putIfAbsent(device, () => {});
      final limits = <String, int>{};
      for (final row in rows as List) {
        if (row case [String id, int n, int ms]) {
          _require(
            _id(id) &&
                n > 0 &&
                ms >= 0 &&
                ms <= 8640000000000000 &&
                !limits.containsKey(id),
          );
          limits[id] = n;
          referenced.add(id);
          final old = byId[id];
          if (old == null || n > old.plays || n == old.plays && ms > old.last) {
            byId[id] = (plays: n, last: ms);
          }
          final track = items['history:$id']?.payload['track'] ?? extra?[id];
          _require(
            track is Map &&
                track['id'] == id &&
                track['title'] is String &&
                track['artist'] is String &&
                track['localPath'] == null,
          );
          final prior = latest[id];
          if (prior == null ||
              ms > prior.$1 ||
              ms == prior.$1 && device.compareTo(prior.$2) > 0) {
            latest[id] = (ms, device);
            tracks[id] = track as Map;
          }
        } else {
          throw const FormatException('Invalid listen count');
        }
      }
      for (final row in recent as List) {
        if (row case [String id, int seq, int ms]) {
          _require(
            seq > 0 &&
                seq <= (limits[id] ?? 0) &&
                ms >= 0 &&
                ms <= 8640000000000000,
          );
          final key = (device, id, seq);
          if (ms > (events[key] ?? -1)) events[key] = ms;
        } else {
          throw const FormatException('Invalid listen event');
        }
      }
    }
    _require(extra == null || extra.keys.every(referenced.contains));
  }

  void write(Map<String, SnapshotItem> items) {
    final ordered = events.keys.toList()
      ..sort((a, b) {
        final time = events[b]!.compareTo(events[a]!);
        if (time != 0) return time;
        final device = a.$1.compareTo(b.$1);
        if (device != 0) return device;
        final id = a.$2.compareTo(b.$2);
        return id != 0 ? id : a.$3.compareTo(b.$3);
      });
    final pages = <String, List<List<Object>>>{};
    for (final key in ordered.take(snapshotHistoryLimit)) {
      (pages[key.$1] ??= []).add([key.$2, key.$3, events[key]!]);
    }
    for (final device in counts.keys.toList()..sort()) {
      final rows = counts[device]!;
      final last = rows.values.fold(1, (int a, b) => a > b.last ? a : b.last);
      items['listens:$device'] = SnapshotItem(
        kind: 'listens',
        id: device,
        deviceId: device,
        updatedAt: last,
        deleted: false,
        payload: {
          'counts': [
            for (final id in rows.keys.toList()..sort())
              [id, rows[id]!.plays, rows[id]!.last],
          ],
          'events': pages[device] ?? [],
        },
      );
    }
    items.remove('listenTracks:tracks');
    final extra = <String, Object?>{};
    var last = 1;
    var owner = '';
    for (final id in tracks.keys.toList()..sort()) {
      if (items['history:$id']?.payload['track'] != null) continue;
      extra[id] = tracks[id];
      final (ms, device) = latest[id]!;
      if (owner.isEmpty ||
          ms > last ||
          ms == last && device.compareTo(owner) > 0) {
        last = ms < 1 ? 1 : ms;
        owner = device;
      }
    }
    if (extra.isNotEmpty) {
      items['listenTracks:tracks'] = SnapshotItem(
        kind: 'listenTracks',
        id: 'tracks',
        deviceId: owner,
        updatedAt: last,
        deleted: false,
        payload: extra,
      );
    }
  }
}
