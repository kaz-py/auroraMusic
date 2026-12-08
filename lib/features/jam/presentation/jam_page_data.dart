import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';

/// State and callbacks the jam page hands to the current theme.
class JamPageData {
  const JamPageData({
    required this.controller,
    this.jam,
    required this.buildDefault,
  });

  final AppController controller;
  final JamController? jam;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
