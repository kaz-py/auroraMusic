import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';

/// Result of asking the server for the current snapshot.
sealed class SnapshotDownload {
  const SnapshotDownload(this.version);
  final int version;
}

class SnapshotContent extends SnapshotDownload {
  const SnapshotContent(super.version, this.items);
  final Map<String, SnapshotItem> items;
}

class SnapshotNotModified extends SnapshotDownload {
  const SnapshotNotModified(super.version);
}

class SnapshotMissing extends SnapshotDownload {
  const SnapshotMissing() : super(0);
}

/// Remote snapshot storage (falsifiable in tests).
abstract class SnapshotRemote {
  bool get paused;

  Future<SnapshotDownload> download({int? knownVersion});

  Future<int> upload({
    required int expectedVersion,
    required Map<String, SnapshotItem> items,
  });
}

/// The upload lost a race: download, merge and retry with [version].
class SnapshotConflict implements Exception {
  const SnapshotConflict(this.version);
  final int version;
}

class SnapshotTooLarge implements Exception {
  const SnapshotTooLarge();
}

class LocalSnapshot {
  const LocalSnapshot({
    required this.items,
    required this.dirty,
    this.revision,
  });
  final int Function()? revision;
  final Map<String, SnapshotItem> items;

  /// Any sync_meta row (or DJ veto) changed since the last successful upload.
  final bool dirty;
}

/// Local snapshot source/applier (implemented by the library-backed store).
abstract class SnapshotLocalStore {
  Future<LocalSnapshot> read(String userId);

  /// Applies the merged snapshot locally. Returns true when visible library
  /// data changed and the caller should reload it.
  Future<bool> apply(
    String userId,
    LocalSnapshot local,
    Map<String, SnapshotItem> merged,
  );
}

/// Downloads, merges, uploads and applies one snapshot per account.
///
/// There are no timers: it runs when an account appears (start-up/sign-in),
/// when the interface calls [syncNow], and best effort when the app pauses or
/// closes. The merge itself is pure Dart in `domain/snapshot.dart`.
class SnapshotSyncService extends ChangeNotifier with WidgetsBindingObserver {
  SnapshotSyncService({
    required this.accounts,
    required this.preferences,
    required this.remote,
    required this.store,
    required this.onPulled,
    this.closeTimeout = const Duration(seconds: 3),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String versionKeyPrefix = 'sync.snapshotVersion.';
  static const String lastSyncKeyPrefix = 'sync.snapshotLastAt.';
  static const int maxAttempts = 3;

  final AccountService accounts;
  final SharedPreferences preferences;
  final SnapshotRemote remote;
  final SnapshotLocalStore store;
  final Future<void> Function() onPulled;
  final Duration closeTimeout;
  final DateTime Function() _clock;

  bool syncing = false;
  DateTime? lastSync;
  String? lastError;
  String? _lastUid;
  bool _again = false;
  bool _observing = false;
  int _generation = 0;

  bool get paused => remote.paused;

  void start() {
    accounts.addListener(_onAccount);
    try {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    } catch (_) {
      // Logic-only tests may not have a binding.
    }
    _onAccount();
  }

  void _onAccount() {
    final uid = accounts.profile?.id;
    if (uid == _lastUid) return;
    _lastUid = uid;
    _generation++;
    if (uid == null) {
      lastSync = null;
      lastError = null;
      notifyListeners();
      return;
    }
    final saved = preferences.getInt('$lastSyncKeyPrefix$uid');
    lastSync = saved == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(saved);
    notifyListeners();
    unawaited(syncNow());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final leaving =
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    if (!leaving) return;
    // Best effort: the operating system may kill the process right after.
    unawaited(syncNow(timeout: closeTimeout));
  }

  /// Syncs now. While another pass is running this schedules one more pass.
  Future<void> syncNow({Duration? timeout}) async {
    final uid = accounts.profile?.id;
    if (uid == null) return;
    if (paused) {
      lastError = CloudBudgetExceeded.message;
      notifyListeners();
      return;
    }
    if (syncing) {
      _again = true;
      return;
    }
    syncing = true;
    lastError = null;
    notifyListeners();
    try {
      final generation = _generation;
      final run = runSync(uid);
      if (timeout == null) {
        await run;
      } else {
        await run.timeout(timeout);
      }
      if (generation == _generation && accounts.profile?.id == uid) {
        lastSync = _clock();
        await preferences.setInt(
          '$lastSyncKeyPrefix$uid',
          lastSync!.millisecondsSinceEpoch,
        );
      }
    } on SnapshotTooLarge {
      lastError =
          'El historial supera el límite de sincronización. Tus escuchas siguen en este dispositivo';
    } on TimeoutException {
      _generation++;
      lastError = 'La sincronización tardó demasiado.';
    } on CloudBudgetExceeded {
      lastError = CloudBudgetExceeded.message;
    } on SnapshotConflict {
      lastError = 'Otra versión cambió en el servidor. Inténtalo de nuevo.';
    } catch (error) {
      lastError = mapAccountError(error).message;
    } finally {
      syncing = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      if (!paused) unawaited(syncNow());
    }
  }

  String _versionKey(String uid) => '$versionKeyPrefix$uid';

  /// One download/merge/upload cycle; a version conflict retries up to
  /// [maxAttempts] times because another device wrote first.
  @visibleForTesting
  Future<void> runSync(String uid) async {
    final generation = _generation;
    bool current() => generation == _generation && accounts.profile?.id == uid;
    var knownVersion = preferences.getInt(_versionKey(uid)) ?? 0;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (!current()) return;
      final download = await remote.download(
        knownVersion: knownVersion > 0 ? knownVersion : null,
      );
      if (!current()) return;
      final local = await store.read(uid);
      if (!current()) return;
      final Map<String, SnapshotItem> merged;
      final int baseVersion;
      final bool upload;
      switch (download) {
        case SnapshotContent(:final version, :final items):
          baseVersion = version;
          merged = mergeSnapshotItems(
            local.items,
            items,
            now: _clock().millisecondsSinceEpoch,
          );
          upload = !snapshotItemsEqual(merged, items);
        case SnapshotNotModified(:final version):
          baseVersion = version;
          merged = mergeSnapshotItems(
            local.items,
            null,
            now: _clock().millisecondsSinceEpoch,
          );
          upload = local.dirty;
        case SnapshotMissing():
          baseVersion = 0;
          merged = mergeSnapshotItems(
            local.items,
            null,
            now: _clock().millisecondsSinceEpoch,
          );
          upload = merged.isNotEmpty;
      }
      try {
        final version = upload
            ? await remote.upload(expectedVersion: baseVersion, items: merged)
            : baseVersion;
        if (!current()) return;
        final changed = await store.apply(uid, local, merged);
        if (!current()) return;
        await preferences.setInt(_versionKey(uid), version);
        if (changed && current()) await onPulled();
        if ((local.revision?.call() ?? 0) != 0) {
          knownVersion = version;
          continue;
        }
        return;
      } on SnapshotConflict {
        // Another device wrote that version and we never read its content, so
        // the next download must be complete: a "not modified" answer would
        // make us overwrite it with only our own items.
        knownVersion = 0;
        if (attempt == maxAttempts - 1) rethrow;
      }
    }
  }

  @override
  void dispose() {
    if (_observing) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
    }
    _generation++;
    accounts.removeListener(_onAccount);
    super.dispose();
  }
}
