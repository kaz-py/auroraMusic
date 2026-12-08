import 'package:aurora_music/features/account/domain/snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

SnapshotItem item(
  String kind,
  String id,
  int updatedAt, {
  String device = 'device_a',
  bool deleted = false,
  Map<String, Object?> payload = const {},
}) => SnapshotItem(
  kind: kind,
  id: id,
  payload: payload,
  updatedAt: updatedAt,
  deviceId: device,
  deleted: deleted,
);

void main() {
  final now = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch;

  test('concurrent edits from two devices both survive', () {
    final local = {
      'favorites:a': item('favorites', 'a', 100, payload: {'id': 'a'}),
    };
    final remote = {
      'favorites:b': item('favorites', 'b', 90, payload: {'id': 'b'}),
      'favorites:c': item('favorites', 'c', 120, payload: {'id': 'c'}),
    };
    final merged = mergeSnapshotItems(local, remote, now: now);
    expect(merged.keys, containsAll(['favorites:a', 'favorites:b']));
    expect(merged['favorites:c'], isNotNull);
  });

  test('newer write wins and equal timestamps fall back to device id', () {
    final local = {'favorites:a': item('favorites', 'a', 100, device: 'a')};
    final remote = {'favorites:a': item('favorites', 'a', 100, device: 'z')};
    expect(
      mergeSnapshotItems(local, remote, now: now)['favorites:a']!.deviceId,
      'z',
    );
    final newerRemote = {
      'favorites:a': item('favorites', 'a', 101, device: 'a'),
    };
    expect(
      mergeSnapshotItems(
        local,
        newerRemote,
        now: now,
      )['favorites:a']!.updatedAt,
      101,
    );
  });

  test('a remote tombstone propagates a deletion', () {
    final local = {'favorites:a': item('favorites', 'a', now - 200)};
    final remote = {
      'favorites:a': item('favorites', 'a', now - 100, deleted: true),
    };
    final merged = mergeSnapshotItems(local, remote, now: now);
    expect(merged['favorites:a']!.deleted, isTrue);
  });

  test('tombstones expire after ninety days', () {
    final old = now - snapshotRetentionMs - 1;
    final fresh = now - snapshotRetentionMs + 60_000;
    final merged = mergeSnapshotItems(
      {
        'favorites:old': item('favorites', 'old', old, deleted: true),
        'favorites:fresh': item('favorites', 'fresh', fresh, deleted: true),
      },
      null,
      now: now,
    );
    expect(merged.keys, ['favorites:fresh']);
  });

  test('history keeps only the newest 500 entries', () {
    final local = {
      for (var i = 0; i < 510; i++)
        'history:$i': item('history', '$i', 1000 + i),
    };
    final merged = mergeSnapshotItems(local, null, now: now);
    expect(merged.length, snapshotHistoryLimit);
    expect(merged.containsKey('history:509'), isTrue);
    expect(merged.containsKey('history:0'), isFalse);
  });

  test('snapshot JSON round-trips and rejects another format', () {
    final items = {
      'favorites:a': item('favorites', 'a', 100, payload: {'id': 'a'}),
    };
    final decoded = decodeSnapshotDocument(encodeSnapshotDocument(items));
    expect(snapshotItemsEqual(decoded!, items), isTrue);
    expect(decodeSnapshotDocument({'format': 2, 'items': {}}), isNull);
  });
}
