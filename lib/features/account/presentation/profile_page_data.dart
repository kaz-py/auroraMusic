import 'package:flutter/foundation.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_stats.dart';

/// State and callbacks the profile page hands to the current theme.
class ProfilePageData {
  const ProfilePageData({
    required this.controller,
    required this.fmtracker,
    required this.range,
    required this.statsFuture,
    required this.onRange,
    required this.onRefresh,
    required this.onHistory,
  });

  final AppController controller;

  /// FMTracker service, or null when this build has none.
  final FmTrackerService? fmtracker;
  final StatsRange range;

  /// Stats for [range], or null while FMTracker is not connected.
  final Future<ListenStats>? Function() statsFuture;
  final ValueChanged<StatsRange> onRange;
  final VoidCallback onRefresh;
  final VoidCallback onHistory;
}
