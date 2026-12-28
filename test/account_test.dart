import 'dart:typed_data';

import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/sync_store.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAvatarStorage implements AvatarStorage {
  final files = <String>{};
  final calls = <String>[];
  bool failProfile = false;
  @override
  Future<void> upload(String path, Uint8List png) async {
    files.add(path);
    calls.add('upload $path');
  }

  @override
  Future<void> remove(String path) async {
    files.remove(path);
    calls.add('remove $path');
  }

  @override
  Future<void> setProfilePath(String? path) async {
    if (failProfile) throw Exception('db');
    calls.add('profile $path');
  }
}

void main() {
  group('avatar', () {
    final png = Uint8List.fromList([1, 2, 3]);
    test('replace uploads, repoints, then deletes previous', () async {
      final s = FakeAvatarStorage()..files.add('u/1.png');
      final path = await replaceAvatar(
        storage: s,
        uid: 'u',
        previous: 'u/1.png',
        png: png,
        millis: 2,
      );
      expect(path, 'u/2.png');
      expect(s.files, {'u/2.png'});
      expect(s.calls, ['upload u/2.png', 'profile u/2.png', 'remove u/1.png']);
    });
    test(
      'failed profile update keeps old file and drops the new one',
      () async {
        final s = FakeAvatarStorage()
          ..files.add('u/1.png')
          ..failProfile = true;
        await expectLater(
          replaceAvatar(
            storage: s,
            uid: 'u',
            previous: 'u/1.png',
            png: png,
            millis: 2,
          ),
          throwsException,
        );
        expect(s.files, {'u/1.png'});
      },
    );
  });

  group('merge', () {
    test('remote wins when absent locally or newer; local wins ties/newer', () {
      final local = {
        'old': const SyncMeta(10, false, true),
        'new': const SyncMeta(50, false, true),
        'tie': const SyncMeta(30, false, false),
      };
      expect(
        remoteWinners(local, {'old': 20, 'new': 20, 'tie': 30, 'only': 5}),
        {'old', 'only'},
      );
    });
  });
}
