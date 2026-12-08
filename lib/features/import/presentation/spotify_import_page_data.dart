import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';

/// State and callbacks the spotify import page hands to the current theme.
class SpotifyImportPageData {
  const SpotifyImportPageData({
    required this.controller,
    required this.buildDefault,
  });

  final AppController controller;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
