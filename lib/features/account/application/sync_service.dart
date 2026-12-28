/// Compatibility alias for the old sync service name.
///
/// The per-item implementation was replaced by [SnapshotSyncService]; keeping
/// the old public type name lets callers outside this feature keep compiling
/// while they move to the snapshot API.
library;

export 'snapshot_sync_service.dart';

import 'snapshot_sync_service.dart';

typedef SyncService = SnapshotSyncService;
