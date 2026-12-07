import 'package:flutter/widgets.dart';

import '../../../app_controller.dart';
import '../../../core/desktop_shell.dart';
import '../../../core/duvet_presence.dart';
import '../../../remote/remote_control_service.dart';
import '../../../shortcuts/shortcut_service.dart';
import '../../../updater/update_controller.dart';
import '../../../voice/voice_command_service.dart';
import '../shell_callbacks.dart';

/// Everything the settings section builders need from the shell, passed
/// explicitly so the sections stay free of shell state.
class ShellSettingsContext {
  const ShellSettingsContext({
    required this.context,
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
    required this.confirm,
  });

  final BuildContext context;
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
  final ShellConfirm confirm;
}
