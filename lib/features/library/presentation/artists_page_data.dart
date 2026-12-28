import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';

/// State and callbacks the artists page hands to the current theme.
class ArtistsPageData {
  const ArtistsPageData({
    required this.tracks,
    required this.onPlay,
    required this.onSearch,
    this.controller,
    this.follow,
    required this.buildDefault,
  });

  final List<Track> tracks;
  final ValueChanged<Track> onPlay;
  final ValueChanged<String> onSearch;
  final AppController? controller;
  final FollowService? follow;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;
}
