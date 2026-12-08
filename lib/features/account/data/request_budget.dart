import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when the per-device daily request budget is exhausted.
class CloudBudgetExceeded implements Exception {
  const CloudBudgetExceeded();
  static const message = 'Sincronización en pausa hasta mañana';
  @override
  String toString() => message;
}

/// Small persisted daily budget for cloud requests (default 250/device/day).
///
/// It is a safety net for the Workers free plan, independent of the server's
/// own quotas. The counter resets at 00:00 UTC and is stored in preferences.
class RequestBudget {
  RequestBudget({
    required this.preferences,
    this.dailyLimit = defaultDailyLimit,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const int defaultDailyLimit = 250;
  static const String keyPrefix = 'cloud.requests.';

  final SharedPreferences preferences;
  final int dailyLimit;
  final DateTime Function() _clock;

  String get _key {
    final now = _clock().toUtc();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '$keyPrefix${now.year}-$month-$day';
  }

  int get used => preferences.getInt(_key) ?? 0;
  int get remaining => (dailyLimit - used).clamp(0, dailyLimit);
  bool get exhausted => used >= dailyLimit;

  /// Consumes [count] requests or throws [CloudBudgetExceeded].
  void consume([int count = 1]) {
    if (!tryConsume(count)) throw const CloudBudgetExceeded();
  }

  /// Returns false when this call would exceed the daily limit.
  bool tryConsume([int count = 1]) {
    final current = used;
    if (current + count > dailyLimit) return false;
    // Fire-and-forget: SharedPreferences writes update the in-memory cache
    // synchronously, and a failed disk write must not break syncing.
    preferences.setInt(_key, current + count);
    return true;
  }
}
