import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';

/// State and callbacks the equalizer page hands to the current theme.
class EqualizerPageData {
  const EqualizerPageData({
    required this.controller,
    this.onClose,
    required this.slushBoard,
    required this.buildDefault,
    this.fullPage = false,
    required this.selected,
    required this.message,
    required this.onSelect,
    required this.onEngage,
    required this.onSave,
    required this.onImport,
    required this.onExport,
  });

  final AppController controller;
  final VoidCallback? onClose;
  final bool slushBoard;

  /// True when the panel is the whole equalizer section of the shell.
  final bool fullPage;

  /// Band being edited and the result of the last preset action.
  final int selected;
  final String? message;
  final ValueChanged<int> onSelect;

  /// Turns the equalizer on after the user touches a control.
  final VoidCallback onEngage;
  final VoidCallback onSave, onImport, onExport;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
