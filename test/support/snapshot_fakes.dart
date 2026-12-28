import 'dart:async';

import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';

/// In-memory snapshot server used by the client integration tests.
class FakeSnapshotRemote implements SnapshotRemote {
  int version = 0;
  Map<String, SnapshotItem> items = {};
  int downloads = 0;
  int uploads = 0;
  int conflictsLeft = 0;

  /// Runs once before the next upload, to let another device write first.
  Future<void> Function()? beforeUpload;
  @override
  bool paused = false;

  @override
  Future<SnapshotDownload> download({int? knownVersion}) async {
    downloads++;
    if (paused) throw Exception('paused');
    if (version == 0) return const SnapshotMissing();
    if (knownVersion == version) return SnapshotNotModified(version);
    return SnapshotContent(version, items);
  }

  @override
  Future<int> upload({
    required int expectedVersion,
    required Map<String, SnapshotItem> items,
  }) async {
    uploads++;
    final hook = beforeUpload;
    beforeUpload = null;
    if (hook != null) await hook();
    if (paused) throw Exception('paused');
    if (conflictsLeft > 0) {
      conflictsLeft--;
      version++;
      throw SnapshotConflict(version);
    }
    if (expectedVersion != version) throw SnapshotConflict(version);
    version++;
    this.items = {...items};
    return version;
  }
}

/// Remote whose download never completes, for the close-time timeout test.
class BlockingSnapshotRemote implements SnapshotRemote {
  final Completer<SnapshotDownload> _download = Completer<SnapshotDownload>();

  @override
  bool get paused => false;

  @override
  Future<SnapshotDownload> download({int? knownVersion}) => _download.future;

  @override
  Future<int> upload({
    required int expectedVersion,
    required Map<String, SnapshotItem> items,
  }) async => expectedVersion + 1;
}
