import 'package:flutter/material.dart';

import 'package:aurora_music/features/settings/presentation/settings_about_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_account_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_advanced_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_appearance_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/features/settings/presentation/settings_library_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/settings_playback_sections.dart';

/// Builds one shared section; null when this build or account has none.
typedef ModernSectionBuilder =
    SettingsSection? Function(ShellSettingsContext ctx);

/// One entry of the Modern side navigation and the shared sections it shows.
class ModernSettingsGroup {
  const ModernSettingsGroup({
    required this.label,
    required this.icon,
    required this.sections,
    this.appearance = false,
    this.account = false,
  });

  final String label;
  final IconData icon;
  final List<ModernSectionBuilder> sections;

  /// Starts with the theme, accent and motion controls.
  final bool appearance;

  /// Starts with the entry to the account page.
  final bool account;
}

/// Groups in the order of the canvas board (Ajustes).
const modernSettingsGroups = <ModernSettingsGroup>[
  ModernSettingsGroup(
    label: 'Apariencia',
    icon: Icons.palette_outlined,
    appearance: true,
    sections: [
      musicBarSection,
      miniPlayerSection,
      windowTraySection,
      playlistViewSection,
    ],
  ),
  ModernSettingsGroup(
    label: 'Audio y caché',
    icon: Icons.volume_up_outlined,
    sections: [equalizerSection, experimentalPlaybackSection, storageSection],
  ),
  ModernSettingsGroup(
    label: 'Cola y reproducción automática',
    icon: Icons.queue_music_rounded,
    sections: [playbackSection, sleepSection],
  ),
  ModernSettingsGroup(
    label: 'Música sin conexión',
    icon: Icons.file_download_outlined,
    sections: [offlineSection],
  ),
  ModernSettingsGroup(
    label: 'Cuenta y servicios',
    icon: Icons.person_outline_rounded,
    account: true,
    sections: [
      profileSection,
      accountSection,
      onlineServicesSection,
      fmtrackerSection,
      discordSection,
    ],
  ),
  ModernSettingsGroup(
    label: 'Atajos',
    icon: Icons.keyboard_alt_outlined,
    sections: [shortcutsSection, remoteControlSection],
  ),
  ModernSettingsGroup(
    label: 'Sincronización por red local',
    icon: Icons.wifi_tethering_rounded,
    sections: [qrTransferSection],
  ),
  ModernSettingsGroup(
    label: 'Comandos de voz',
    icon: Icons.mic_none_rounded,
    sections: [voiceSection],
  ),
  ModernSettingsGroup(
    label: 'Acerca de y actualizaciones',
    icon: Icons.info_outline_rounded,
    sections: [updatesSection, toolsSection, aboutSection],
  ),
];

/// Group index for each tab of the shell's legacy six-tab index (Apariencia,
/// Reproducción, Biblioteca, Cuenta y servicios, Avanzado, Acerca de). The
/// profile menu still opens Settings by that index.
const _groupForLegacyTab = [0, 2, 1, 4, 5, 8];

/// Modern group shown for a legacy tab index; unknown tabs open Apariencia.
int modernGroupForLegacyTab(int tab) =>
    tab >= 0 && tab < _groupForLegacyTab.length ? _groupForLegacyTab[tab] : 0;

/// Context the shared section builders read, taken from the page data.
ShellSettingsContext modernSettingsContext(
  BuildContext context,
  SettingsPageData data, {
  VoidCallback? onOpenAccount,
}) => ShellSettingsContext(
  onOpenAccount: onOpenAccount,
  context: context,
  controller: data.controller,
  updates: data.updates,
  voice: data.voice,
  remote: data.remote,
  desktop: data.desktop,
  duvet: data.duvet,
  shortcuts: data.shortcuts,
  miniWindow: data.miniWindow,
  onSetMiniWindow: data.onSetMiniWindow,
  onManageDownloads: data.onManageDownloads,
  onSearch: data.onSearch,
  confirm: data.confirm,
);
