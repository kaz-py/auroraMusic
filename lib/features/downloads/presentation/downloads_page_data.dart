import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/downloads/application/video_downloads_controller.dart';

/// State and callbacks the downloads page hands to the current theme.
class DownloadsPageData {
  const DownloadsPageData({
    required this.controller,
    required this.sizes,
    required this.tab,
    required this.filter,
    required this.onTab,
    required this.onFilter,
    required this.onPending,
    required this.videos,
    this.onSection,
  });

  /// Opens another shell section; null outside the shell.
  final ValueChanged<int>? onSection;

  final VideoDownloadsController videos;

  final AppController controller;
  final Map<String, int> sizes;
  final int tab;
  final String filter;
  final ValueChanged<int> onTab;
  final ValueChanged<String> onFilter;
  final ValueChanged<String> onPending;
}
