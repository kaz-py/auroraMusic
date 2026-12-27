import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_flow.dart';

/// State and callbacks the spotify import page hands to the current theme.
class SpotifyImportPageData {
  const SpotifyImportPageData({
    required this.controller,
    required this.flow,
    required this.buildDefault,
    this.onOpenLibrary,
  });

  final AppController controller;

  /// State and actions of the import, shared by every layout.
  final SpotifyImportFlow flow;

  /// Shows the library; null when the page is a dialog.
  final VoidCallback? onOpenLibrary;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
