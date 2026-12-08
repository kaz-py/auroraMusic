import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/application/studio_controller.dart';

/// State and callbacks the studio page hands to the current theme.
class StudioPageData {
  const StudioPageData({
    required this.createController,
    required this.library,
    this.search,
    this.onClose,
    required this.studio,
    required this.buildDefault,
  });

  final StudioController Function() createController;
  final List<Track> Function() library;
  final Future<List<Track>> Function(String query)? search;
  final VoidCallback? onClose;
  final StudioController studio;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
