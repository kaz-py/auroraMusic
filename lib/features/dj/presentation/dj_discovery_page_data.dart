import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/dj/application/discovery_controller.dart';

/// State and callbacks the dj discovery page hands to the current theme.
class DjDiscoveryPageData {
  const DjDiscoveryPageData({
    required this.controller,
    required this.onSearch,
    required this.discovery,
    required this.buildDefault,
    this.onOpenPlayer,
  });

  final AppController controller;
  final VoidCallback onSearch;

  /// Opens the full player; null when the host has none.
  final VoidCallback? onOpenPlayer;
  final DjDiscoveryController discovery;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
