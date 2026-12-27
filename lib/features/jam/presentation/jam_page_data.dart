import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';

/// Opens the «Invitar» sheet of a Jam.
typedef JamInviteOpener =
    Future<void> Function(BuildContext context, JamController jam);

/// State and callbacks the jam page hands to the current theme.
class JamPageData {
  const JamPageData({
    required this.controller,
    this.jam,
    required this.buildDefault,
    required this.openInvite,
  });

  final AppController controller;
  final JamController? jam;

  /// Builds the shared default layout (the page state stays with the page).
  final WidgetBuilder buildDefault;

  /// Opens the invitation sheet (themed by the active theme).
  final JamInviteOpener openInvite;
}
