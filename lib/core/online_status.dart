import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/core/feature_flags.dart';

/// How Aurora uses online services (cloud account, friends, online Jam). The
/// local network (Jam by QR) does not depend on this.
enum OnlineMode {
  /// Used if the server responds; otherwise Aurora stays local and retries on
  /// its own every few minutes.
  auto,

  /// Local only: the server is never contacted.
  off,
}

/// Does the server respond? A cheap probe to `/health` with a cached result: a
/// paused project does not make every screen wait, and recovery is detected and
/// announced to listeners.
class OnlineStatus extends ChangeNotifier {
  OnlineStatus({
    required SharedPreferences preferences,
    bool? enabled,
    Future<bool> Function(Duration timeout)? probe,
    this.timeout = const Duration(seconds: 4),
    this.upTtl = const Duration(minutes: 5),
    this.downTtl = const Duration(minutes: 2),
    DateTime Function()? clock,
  }) : _enabled = enabled,
       _prefs = preferences,
       _probe = probe ?? _healthProbe,
       _clock = clock ?? DateTime.now;

  static const modeKey = 'onlineServicesMode';

  /// General switch ([kCloudEnabled]): off means nothing contacts the server.
  final bool? _enabled;
  bool get enabled => _enabled ?? cloudServicesEnabled;
  final SharedPreferences _prefs;
  final Future<bool> Function(Duration timeout) _probe;
  final Duration timeout, upTtl, downTtl;
  final DateTime Function() _clock;

  bool? _reachable;
  DateTime? _checkedAt;
  Future<bool>? _checking;
  Timer? _retry;
  final _recovered = <void Function()>[];

  OnlineMode get mode =>
      !enabled || _prefs.getString(modeKey) == OnlineMode.off.name
      ? OnlineMode.off
      : OnlineMode.auto;

  /// Last known result (`null` = not checked yet or local mode).
  bool? get lastKnown => mode == OnlineMode.off ? false : _reachable;

  /// Readable reason when this build lacks cloud configuration.
  String? get configurationProblem => CloudConfig.environmentProblem;

  Future<void> setMode(OnlineMode value) async {
    await _prefs.setString(modeKey, value.name);
    _reachable = null;
    _checkedAt = null;
    _retry?.cancel();
    notifyListeners();
    if (value == OnlineMode.auto) unawaited(available(force: true));
  }

  /// Called when the server comes back after being down.
  void onRecovered(void Function() callback) => _recovered.add(callback);

  /// `true` if online services can be used now. Without cloud configuration
  /// there is nothing to reach, so they stay off.
  Future<bool> available({bool force = false}) {
    if (!enabled || mode == OnlineMode.off) return Future.value(false);
    final cached = _reachable;
    final at = _checkedAt;
    if (!force && cached != null && at != null) {
      final ttl = cached ? upTtl : downTtl;
      if (_clock().difference(at) < ttl) return Future.value(cached);
    }
    return _checking ??= _check().whenComplete(() => _checking = null);
  }

  Future<bool> _check() async {
    bool ok;
    try {
      ok = await _probe(timeout);
    } catch (_) {
      ok = false;
    }
    final before = _reachable;
    _reachable = ok;
    _checkedAt = _clock();
    _retry?.cancel();
    if (!ok && mode == OnlineMode.auto) {
      // Keep probing in the background: everything reconnects on recovery.
      _retry = Timer(downTtl, () => unawaited(available(force: true)));
    }
    if (before != ok) notifyListeners();
    if (ok && before == false) {
      for (final callback in List.of(_recovered)) {
        callback();
      }
    }
    return ok;
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  static Future<bool> _healthProbe(Duration timeout) async {
    final config = CloudConfig.fromEnvironment;
    if (config == null) return false; // no configuration: cloud stays off
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final response =
          await (await client
                  .getUrl(config.cloudBase.resolve('/health'))
                  .timeout(timeout))
              .close()
              .timeout(timeout);
      await response.drain<void>();
      // 5xx = paused or down; any other response is a live server.
      return response.statusCode < 500;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
