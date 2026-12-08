import 'package:flutter/foundation.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/lastfm/application/lastfm_service.dart';
import 'package:aurora_music/features/lastfm/application/lastfm_stats.dart';

/// State and callbacks the profile page hands to the current theme.
class ProfilePageData {
  const ProfilePageData({
    required this.controller,
    required this.lastfm,
    required this.range,
    required this.statsFuture,
    required this.onRange,
    required this.onRefresh,
  });

  final AppController controller;

  /// Last.fm service, or null when this build has none.
  final LastfmService? lastfm;
  final StatsRange range;

  /// Stats for [range], or null while Last.fm is not connected.
  final Future<ListenStats>? Function() statsFuture;
  final ValueChanged<StatsRange> onRange;
  final VoidCallback onRefresh;
}
