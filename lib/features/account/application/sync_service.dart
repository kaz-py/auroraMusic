import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';
import 'package:aurora_music/features/account/data/sync_store.dart';

/// Remote store used by [SyncService] (falsifiable in tests).
abstract class SyncRemote {
  /// Rows of [table] with updated_at >= [since] (the edge repeats on purpose:
  /// a batch shares a timestamp and may split across pages).
  Future<List<Map<String, dynamic>>> pull(
    String table,
    String? since,
    int limit,
  );

  /// Uploads [rows] and returns each row key with its server updated_at.
  Future<List<Map<String, dynamic>>> push(
    String table,
    String conflict,
    List<Map<String, dynamic>> rows,
  );
}

/// Used when no cloud account is configured: syncing becomes a no-op.
class _NoopSyncRemote implements SyncRemote {
  const _NoopSyncRemote();
  @override
  Future<List<Map<String, dynamic>>> pull(
    String table,
    String? since,
    int limit,
  ) => Future.value(const []);
  @override
  Future<List<Map<String, dynamic>>> push(
    String table,
    String conflict,
    List<Map<String, dynamic>> rows,
  ) => Future.value(const []);
}

class _Kind {
  const _Kind(this.table, this.key);
  final String table, key; // key = key column (taste: user_id)
  String get conflict => key == 'user_id' ? 'user_id' : 'user_id,$key';
}

const _kindDefs = {
  'favorites': _Kind('user_favorites', 'track_id'),
  'playlists': _Kind('user_playlists', 'id'),
  'history': _Kind('user_history', 'track_id'),
  'taste': _Kind('user_taste', 'user_id'),
};

class SyncService extends ChangeNotifier with WidgetsBindingObserver {
  SyncService({
    required this.accounts,
    required this.database,
    required this.preferences,
    required this.onPulled,
    SyncRemote? remote,
    // Local changes wait 5 minutes (groups bursts: favorites, plays...) before
    // uploading, as the cloud contract requires.
    this.debounce = const Duration(minutes: 5),
    this.pullEvery = const Duration(minutes: 30),
    this.slowKindsEvery = const Duration(minutes: 10),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _remote = remote ?? const _NoopSyncRemote();

  final AccountService accounts;
  final LibraryDatabase database;
  final SharedPreferences preferences;

  /// Called when syncing changed local data (reload memory).
  final Future<void> Function() onPulled;
  final Duration debounce, pullEvery, slowKindsEvery;
  final DateTime Function() _clock;
  final SyncRemote _remote;
  DateTime? _lastPull;
  final _lastPush = <String, DateTime>{};

  bool syncing = false;
  DateTime? lastSync;
  String? lastError;
  Timer? _timer;
  Timer? _pullTimer;
  String? _lastUid;
  bool _again = false;
  bool _foreground = true;
  bool _observing = false;

  /// True when the daily client budget stopped syncing until tomorrow.
  bool get paused => lastError == CloudBudgetExceeded.message;

  void start() {
    database.onLocalChange = _schedule;
    accounts.addListener(_onAccount);
    try {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
      _foreground =
          WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    } catch (_) {
      // Logic-only tests without a binding: foreground is the default.
    }
    _startPullTimer();
    _onAccount();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    _startPullTimer();
    if (!foreground) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    // Local changes made in the background wait for this first foreground sync.
    if (_lastUid != null) unawaited(syncNow(pull: true));
  }

  /// Foreground-only pull timer; it never runs while the app is hidden.
  void _startPullTimer() {
    _pullTimer?.cancel();
    _pullTimer = null;
    if (!_foreground) return;
    _pullTimer = Timer.periodic(pullEvery, (_) {
      if (_foreground && _lastUid != null) unawaited(syncNow(pull: true));
    });
  }

  void _onAccount() {
    final uid = accounts.profile?.id;
    if (uid == _lastUid) return;
    _lastUid = uid;
    if (uid == null) {
      _timer?.cancel();
      lastSync = null;
      notifyListeners();
    } else {
      unawaited(syncNow());
    }
  }

  void _schedule() {
    if (_lastUid == null || !_foreground) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(syncNow()));
  }

  /// Synchronises. Without an explicit [pull], new remote data is fetched at
  /// most every [pullEvery]: a local change only uploads pending rows.
  Future<void> syncNow({bool? pull}) async {
    final uid = accounts.profile?.id;
    if (uid == null) return;
    if (syncing) {
      _again = true;
      return;
    }
    syncing = true;
    lastError = null;
    notifyListeners();
    try {
      final last = _lastPull;
      final doPull =
          pull ?? (last == null || _clock().difference(last) >= pullEvery);
      await runSync(uid, pull: doPull);
      lastSync = DateTime.now();
    } on CloudBudgetExceeded {
      lastError = CloudBudgetExceeded.message;
    } catch (e) {
      lastError = mapAccountError(e).message;
    } finally {
      syncing = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      _schedule();
    }
  }

  /// One full cycle: download new rows, resolve, upload pending ones.
  @visibleForTesting
  Future<void> runSync(String uid, {bool pull = true}) async {
    if (preferences.getString('sync.lastUser') != uid) {
      // Another account on this device: union local data with that account.
      await database.markAllSyncDirty();
    }
    await database.seedSyncMeta();
    var changed = false;
    if (pull) {
      for (final kind in syncKinds) {
        changed |= await _pull(uid, kind);
      }
      _lastPull = _clock();
    }
    for (final kind in syncKinds) {
      await _push(kind, force: pull);
    }
    await preferences.setString('sync.lastUser', uid);
    if (changed) await onPulled();
  }

  String _wmKey(String uid, String kind) => 'sync.wm.$uid.$kind';

  Future<bool> _pull(String uid, String kind) async {
    final def = _kindDefs[kind]!;
    var since = preferences.getString(_wmKey(uid, kind));
    var changed = false;
    while (true) {
      final rows = await _remote.pull(def.table, since, 500);
      if (rows.isEmpty) break;
      final remote = {
        for (final r in rows)
          _keyOf(def, uid, r): DateTime.parse(
            r['updated_at'] as String,
          ).millisecondsSinceEpoch,
      };
      final meta = await database.readSyncMeta(kind);
      final winners = remoteWinners(meta, remote);
      for (final r in rows) {
        final key = _keyOf(def, uid, r);
        if (!winners.contains(key)) continue;
        if (await database.applyRemoteRow(kind, r)) {
          await database.setSyncMeta(
            kind,
            key,
            remote[key]!,
            r['deleted'] == true,
          );
          changed = true;
        }
      }
      since = rows.last['updated_at'] as String;
      await preferences.setString(_wmKey(uid, kind), since);
      if (rows.length < 500) break;
    }
    return changed;
  }

  String _keyOf(_Kind def, String uid, Map<String, dynamic> r) =>
      def.key == 'user_id' ? '1' : r[def.key] as String;

  /// History and DJ taste change on every play and are not urgent: except on a
  /// full sync, they upload at most every [slowKindsEvery].
  static const _slowKinds = {'history', 'taste'};

  Future<void> _push(String kind, {bool force = false}) async {
    final def = _kindDefs[kind]!;
    final lastPush = _lastPush[kind];
    if (!force &&
        _slowKinds.contains(kind) &&
        lastPush != null &&
        _clock().difference(lastPush) < slowKindsEvery) {
      return;
    }
    final meta = await database.readSyncMeta(kind);
    final keys = await database.dirtySyncKeys(kind);
    for (var i = 0; i < keys.length; i += 100) {
      final sent = <String, int>{};
      final rows = <Map<String, dynamic>>[];
      for (final key in keys.skip(i).take(100)) {
        final m = meta[key];
        if (m == null) continue;
        final row = await database.buildSyncRow(kind, key, m.deleted);
        if (row == null) continue;
        rows.add({...row, 'updated_at': m.updatedAt});
        sent[key] = m.updatedAt;
      }
      if (rows.isEmpty) continue;
      final back = await _remote.push(def.table, def.conflict, rows);
      _lastPush[kind] = _clock();
      for (final r in back) {
        final key = _keyOf(def, '', r);
        final ts = sent[key];
        if (ts == null) continue;
        await database.clearSyncDirty(
          kind,
          key,
          ts,
          DateTime.parse(r['updated_at'] as String).millisecondsSinceEpoch,
        );
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pullTimer?.cancel();
    if (_observing) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
    }
    accounts.removeListener(_onAccount);
    database.onLocalChange = null;
    super.dispose();
  }
}
