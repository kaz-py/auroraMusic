import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/account/data/request_budget.dart';

/// Per-device daily budget for snapshot traffic: 10 uploads and 20 downloads.
///
/// The server has its own strict daily cap; this one keeps a single client
/// from consuming the free Workers/D1 allowance. Counters reset at 00:00 UTC.
class SnapshotBudget {
  SnapshotBudget({
    required this.preferences,
    DateTime Function()? clock,
    this.uploadLimit = defaultUploadLimit,
    this.downloadLimit = defaultDownloadLimit,
  }) : _clock = clock ?? DateTime.now;

  static const int defaultUploadLimit = 10;
  static const int defaultDownloadLimit = 20;
  static const String keyPrefix = 'cloud.snapshot.';

  final SharedPreferences preferences;
  final int uploadLimit;
  final int downloadLimit;
  final DateTime Function() _clock;

  String get _day {
    final now = _clock().toUtc();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  String get _uploadKey => '${keyPrefix}uploads.$_day';
  String get _downloadKey => '${keyPrefix}downloads.$_day';

  int get uploadsUsed => preferences.getInt(_uploadKey) ?? 0;
  int get downloadsUsed => preferences.getInt(_downloadKey) ?? 0;
  int get uploadsRemaining => (uploadLimit - uploadsUsed).clamp(0, uploadLimit);
  int get downloadsRemaining =>
      (downloadLimit - downloadsUsed).clamp(0, downloadLimit);

  /// True when either direction is exhausted until the next UTC day.
  bool get paused =>
      uploadsUsed >= uploadLimit || downloadsUsed >= downloadLimit;

  bool tryUpload() {
    if (uploadsUsed >= uploadLimit) return false;
    preferences.setInt(_uploadKey, uploadsUsed + 1);
    return true;
  }

  bool tryDownload() {
    if (downloadsUsed >= downloadLimit) return false;
    preferences.setInt(_downloadKey, downloadsUsed + 1);
    return true;
  }

  /// Throws the shared pause message when an upload is not allowed.
  void consumeUpload() {
    if (!tryUpload()) throw const CloudBudgetExceeded();
  }

  /// Throws the shared pause message when a download is not allowed.
  void consumeDownload() {
    if (!tryDownload()) throw const CloudBudgetExceeded();
  }
}
