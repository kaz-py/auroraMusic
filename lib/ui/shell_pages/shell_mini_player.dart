import 'package:flutter/widgets.dart';

import '../../app_controller.dart';
import '../../jam/jam_controller.dart';
import '../mini_player/mini_player_host.dart';

/// Builds the themed mini player / transport bar for the shell.
Widget buildShellMiniPlayer({
  required AppController controller,
  required int section,
  required bool rail,
  required MiniPlayerPlacement placement,
  required JamController? jam,
  required MuteMemory mute,
  required VoidCallback onOpenPlayer,
  required VoidCallback onTogglePlay,
  required VoidCallback onOpenQueue,
  required VoidCallback onOpenLyrics,
  required VoidCallback? onOpenMini,
}) => MiniPlayerHost(
  controller: controller,
  section: section,
  rail: rail,
  placement: placement,
  jam: jam,
  onOpenPlayer: onOpenPlayer,
  onTogglePlay: onTogglePlay,
  onOpenQueue: onOpenQueue,
  onOpenLyrics: onOpenLyrics,
  onOpenMini: onOpenMini,
  mute: mute,
);
