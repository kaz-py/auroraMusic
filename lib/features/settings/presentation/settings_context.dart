import 'package:flutter/widgets.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/desktop_shell.dart';
import 'package:aurora_music/features/discord/application/duvet_presence.dart';
import 'package:aurora_music/features/remote/application/remote_control_service.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/features/updater/application/update_controller.dart';
import 'package:aurora_music/features/voice/application/voice_command_service.dart';
import 'package:aurora_music/shared/widgets/shell_callbacks.dart';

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
    this.onOpenAccount,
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

  /// Shows the account page in place of Settings; null pushes it as a route.
  final VoidCallback? onOpenAccount;
}
