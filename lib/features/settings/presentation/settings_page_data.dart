import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/desktop_shell.dart';
import 'package:aurora_music/features/discord/application/duvet_presence.dart';
import 'package:aurora_music/features/remote/application/remote_control_service.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/features/updater/application/update_controller.dart';
import 'package:aurora_music/features/voice/application/voice_command_service.dart';
import 'package:aurora_music/shared/widgets/shell_callbacks.dart';

/// State and callbacks the settings page hands to the current theme.
class SettingsPageData {
  const SettingsPageData({
    required this.controller,
    required this.updates,
    required this.voice,
    required this.remote,
    required this.desktop,
    required this.duvet,
    required this.shortcuts,
    required this.miniWindow,
    required this.onSetMiniWindow,
    required this.onManageDownloads,
    required this.onSearch,
    required this.selectedTab,
    required this.onSelectTab,
    required this.expanded,
    required this.openSerial,
    required this.confirm,
  });

  final AppController controller;
  final UpdateController updates;
  final VoiceCommandService voice;
  final RemoteControlService remote;
  final DesktopShell desktop;
  final DuvetPresence duvet;
  final ShortcutService shortcuts;
  final bool miniWindow;
  final ValueChanged<bool> onSetMiniWindow;
  final VoidCallback onManageDownloads;
  final VoidCallback onSearch;
  final int selectedTab;
  final ValueChanged<int> onSelectTab;
  final Map<String, bool> expanded;
  final int openSerial;
  final ShellConfirm confirm;
}
