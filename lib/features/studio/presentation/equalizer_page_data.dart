import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';

/// State and callbacks the equalizer page hands to the current theme.
class EqualizerPageData {
  const EqualizerPageData({
    required this.controller,
    this.onClose,
    required this.slushBoard,
    required this.buildDefault,
  });

  final AppController controller;
  final VoidCallback? onClose;
  final bool slushBoard;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
