import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/library_snapshot_store.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';
import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cloud_fakes.dart';
import 'support/snapshot_fakes.dart';

const _config = CloudConfig(
  cloudUrl: 'https://aurora.test',
  discordClientId: '1234567890',
);
const _identity = CloudIdentity(id: 'discord:1', username: 'ana');

Future<AccountService> _accounts() async {
  final accounts = AccountService(
    config: _config,
    auth: FakeAuthService(identity: _identity),
    http: FakeCloudHttp()
      ..handler = (_) async => const CloudHttpResponse(200, '{}'),
  );
  await accounts.init();
  return accounts;
}

Future<(LibraryDatabase, SnapshotSyncService, SharedPreferences)> _device(
  SnapshotRemote remote, {
  required String deviceId,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final database = LibraryDatabase.memory();
  addTearDown(database.close);
  final accounts = await _accounts();
  addTearDown(accounts.dispose);
  final sync = SnapshotSyncService(
    accounts: accounts,
    preferences: preferences,
    remote: remote,
    store: LibrarySnapshotStore(
      database: database,
      preferences: preferences,
      deviceId: deviceId,
    ),
    onPulled: () async {},
  );
  addTearDown(sync.dispose);
  return (database, sync, preferences);
}

Track track(String id) => Track(id: id, title: id, artist: 'Artist $id');

void main() {
  test('listens converge across conflict, concurrent play and 304', () async {
    final remote = FakeSnapshotRemote();
    final (a, first, _) = await _device(remote, deviceId: 'a');
    final (b, second, _) = await _device(remote, deviceId: 'b');
    final uid = _identity.id;
    await a.recordListen(track('private'), '', 'a');
    for (var i = 0; i < 2; i++) {
      await a.recordListen(track('song'), uid, 'a');
      await b.recordListen(track('song'), uid, 'b');
    }
    expect(remote.uploads, 0);
    await first.runSync(uid);
    remote.conflictsLeft = 1;
    remote.beforeUpload = () => b.recordListen(track('song'), uid, 'b');
    await second.runSync(uid);
    await first.runSync(uid);
    expect((await a.readListens(uid, top: true)).single.plays, 5);
    expect((await b.readListens(uid, top: false)), hasLength(5));
    expect(remote.items.toString(), isNot(contains('private')));
    final uploads = remote.uploads;
    await first.runSync(uid);
    await second.runSync(uid);
    expect(remote.uploads, uploads);
  });

  test(
    'sign out before a download resolves prevents upload and apply',
    () async {
      final remote = FakeSnapshotRemote();
      final (db, sync, prefs) = await _device(remote, deviceId: 'one');
      await db.recordListen(track('a'), _identity.id, 'one');
      final run = sync.runSync(_identity.id);
      await sync.accounts.signOut();
      await run;
      expect(
        prefs.getInt('${SnapshotSyncService.versionKeyPrefix}${_identity.id}'),
        isNull,
      );
      expect(remote.uploads, 0);
      expect(await db.readListens(_identity.id, top: true), hasLength(1));
    },
  );

  test('two devices merge concurrent edits and deletions', () async {
    final remote = FakeSnapshotRemote();
    final (db1, sync1, _) = await _device(remote, deviceId: 'd1');
    final (db2, sync2, _) = await _device(remote, deviceId: 'd2');

    await db1.saveTrack(track('a'));
    await db1.setFavorite('a', true);
    await sync1.runSync(_identity.id);
    await sync2.runSync(_identity.id);
    expect(await db2.readFavorites(), {'a'});

    // Device 1 adds b while offline; device 2 adds c and syncs first.
    await db1.saveTrack(track('b'));
    await db1.setFavorite('b', true);
    await db2.saveTrack(track('c'));
    await db2.setFavorite('c', true);
    await sync2.runSync(_identity.id);
    await sync1.runSync(_identity.id);
    expect(await db1.readFavorites(), {'a', 'b', 'c'});
    expect(
      remote.items.keys,
      containsAll(['favorites:a', 'favorites:b', 'favorites:c']),
    );

    // The deletion from device 1 reaches device 2.
    await db1.setFavorite('b', false);
    await sync1.runSync(_identity.id);
    await sync2.runSync(_identity.id);
    expect(await db2.readFavorites(), {'a', 'c'});
    expect(remote.items['favorites:b']!.deleted, isTrue);
  });

  test('a 412 conflict re-downloads, merges and retries once', () async {
    final remote = FakeSnapshotRemote();
    final (db, sync, _) = await _device(remote, deviceId: 'd1');
    await db.saveTrack(track('a'));
    await db.setFavorite('a', true);

    remote.conflictsLeft = 1;
    await sync.runSync(_identity.id);

    expect(remote.uploads, 2);
    expect(remote.version, 2);
    expect(remote.items.containsKey('favorites:a'), isTrue);
  });

  test('a 412 conflict keeps what another device wrote meanwhile', () async {
    final remote = FakeSnapshotRemote();
    final (db1, sync1, _) = await _device(remote, deviceId: 'd1');
    final (db2, sync2, _) = await _device(remote, deviceId: 'd2');
    await db1.saveTrack(track('a'));
    await db1.setFavorite('a', true);
    await sync1.runSync(_identity.id);

    await db1.saveTrack(track('b'));
    await db1.setFavorite('b', true);
    await db2.saveTrack(track('c'));
    await db2.setFavorite('c', true);
    // Device 2 uploads between device 1's download and its upload.
    remote.beforeUpload = () => sync2.runSync(_identity.id);
    await sync1.runSync(_identity.id);

    expect(
      remote.items.keys,
      containsAll(['favorites:a', 'favorites:b', 'favorites:c']),
    );
    expect(await db1.readFavorites(), {'a', 'b', 'c'});
  });

  test('close-time sync is best effort and respects the timeout', () async {
    final remote = BlockingSnapshotRemote();
    final (_, sync, _) = await _device(remote, deviceId: 'd1');

    await sync.syncNow(timeout: const Duration(milliseconds: 20));
    expect(sync.lastError, 'La sincronización tardó demasiado.');
    expect(sync.syncing, isFalse);
  });

  test('a paused budget keeps the Spanish pause message', () async {
    final remote = FakeSnapshotRemote()..paused = true;
    final (db, sync, _) = await _device(remote, deviceId: 'd1');
    await db.setFavorite('a', true);

    await sync.syncNow();
    expect(sync.lastError, 'Sincronización en pausa hasta mañana');
    expect(remote.downloads, 0);
  });

  test('DJ vetoes travel as vetoes items and apply back locally', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = LibraryDatabase.memory();
    addTearDown(database.close);
    var rows = <Map<String, Object?>>[];
    final store = LibrarySnapshotStore(
      database: database,
      preferences: preferences,
      deviceId: 'd1',
      clock: () => DateTime.utc(2026, 1, 1, 12),
      vetoRows: () => rows,
      applyVetoes: (items) async {
        rows = [
          for (final item in items)
            if (!item.deleted) {...item.payload, 'kind': 'vetoes'},
        ];
      },
    );

    final remoteArtist = SnapshotItem(
      kind: 'vetoes',
      id: 'artist:north',
      payload: const {'type': 'artist', 'artist': 'North'},
      updatedAt: DateTime.utc(2026, 1, 1, 11).millisecondsSinceEpoch,
      deviceId: 'd2',
      deleted: false,
    );
    final local = await store.read('u1');
    final merged = mergeSnapshotItems(local.items, {
      remoteArtist.key: remoteArtist,
    }, now: DateTime.utc(2026, 1, 1, 12).millisecondsSinceEpoch);
    await store.apply('u1', local, merged);
    expect(rows.single['artist'], 'North');

    final afterRemote = await store.read('u1');
    expect(afterRemote.dirty, isFalse);
    expect(afterRemote.items.containsKey(remoteArtist.key), isTrue);

    rows = [];
    final afterRemoval = await store.read('u1');
    expect(afterRemoval.dirty, isTrue);
    expect(afterRemoval.items[remoteArtist.key]!.deleted, isTrue);
  });
}
