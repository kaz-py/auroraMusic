import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart'
    show MuteMemory;
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';

/// Runs a configurable keyboard shortcut against the controller. Shell state
/// (navigation, panels, focus) arrives through the callbacks.
void runShellShortcut(
  BuildContext context,
  AppController c,
  ShortcutId id, {
  required Future<void> Function() togglePlay,
  required ValueChanged<int> navigate,
  required FocusNode searchFocus,
  required MuteMemory mute,
  required VoidCallback toggleSidebar,
  required VoidCallback toggleAside,
}) {
  final seek = const Duration(seconds: 5);
  switch (id) {
    case ShortcutId.playPause:
      togglePlay();
    case ShortcutId.next:
      c.next();
    case ShortcutId.previous:
      c.previous();
    case ShortcutId.shuffle:
      c.setShuffle(!c.shuffle);
    case ShortcutId.repeat:
      c.cycleRepeat();
    case ShortcutId.mute:
      mute.toggle(c);
    case ShortcutId.volumeUp:
      c.setVolume(c.audio.volume + 0.05);
    case ShortcutId.volumeDown:
      c.setVolume(c.audio.volume - 0.05);
    case ShortcutId.seekForward:
    case ShortcutId.seekBack:
      final target =
          c.audio.position + (id == ShortcutId.seekForward ? seek : -seek);
      final max = c.audio.duration;
      c.seek(
        target < Duration.zero
            ? Duration.zero
            : (max > Duration.zero && target > max ? max : target),
      );
    case ShortcutId.favorite:
      final track = c.currentTrack;
      if (track != null) c.toggleFavorite(track);
    case ShortcutId.jam:
      navigate(9);
    case ShortcutId.queue:
      navigate(5);
    case ShortcutId.home:
      navigate(0);
    case ShortcutId.search:
      navigate(1);
    case ShortcutId.library:
      navigate(2);
    case ShortcutId.downloads:
      navigate(3);
    case ShortcutId.searchFocus:
      navigate(1);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => searchFocus.requestFocus(),
      );
    case ShortcutId.vinyl:
      navigate(4);
    case ShortcutId.lyrics:
      navigate(6);
    case ShortcutId.equalizer:
      showEqualizerSheet(context, c);
    case ShortcutId.sleep:
      c.setSleepTimer(
        c.sleepRemaining == null ? const Duration(minutes: 30) : null,
      );
    case ShortcutId.addToQueue:
    case ShortcutId.addToJam:
      break; // handled by the focused row (TrackActionsRegion)
    case ShortcutId.toggleSidebar:
      toggleSidebar();
    case ShortcutId.toggleAside:
      toggleAside();
  }
}
