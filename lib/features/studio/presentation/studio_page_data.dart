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
    required this.requestClose,
    required this.onKey,
    required this.keyboardFocus,
    required this.searchFocus,
    this.playlists,
  });

  final StudioController Function() createController;
  final List<Track> Function() library;
  final Future<List<Track>> Function(String query)? search;
  final VoidCallback? onClose;
  final StudioController studio;

  /// Leaves the Studio, asking first while a recording is running.
  final VoidCallback requestClose;

  /// Keyboard shortcuts of the mixer, with the nodes they depend on.
  final FocusOnKeyEventCallback onKey;
  final FocusNode keyboardFocus, searchFocus;
  final List<MusicPlaylist> Function()? playlists;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
