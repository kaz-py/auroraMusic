import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/desktop_shell.dart';
import 'package:aurora_music/features/discord/application/duvet_presence.dart';
import 'package:aurora_music/features/remote/application/remote_control_service.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/features/updater/application/update_controller.dart';
import 'package:aurora_music/features/voice/application/voice_command_service.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/shared/widgets/shell_callbacks.dart';
import 'package:aurora_music/shared/widgets/shell_chip.dart';
import 'package:aurora_music/shared/widgets/shell_page_layout.dart';
import 'package:aurora_music/features/settings/presentation/settings_account_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_advanced_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_appearance_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_about_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';
import 'package:aurora_music/features/settings/presentation/settings_library_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_playback_sections.dart';

/// Settings tab labels, also shown by the shell scope.
const shellSettingsTabs = [
  'Apariencia',
  'Reproducción',
  'Biblioteca',
  'Cuenta y servicios',
  'Avanzado',
  'Acerca de',
];

/// Extra words for the settings search box, by section title.
const _settingsKeywords = <String, String>{
  'Perfil': 'foto avatar nombre estadísticas',
  'Cuenta': 'sesión correo sincronizar usuario',
  'Comandos de voz': 'micrófono voz habla aurora',
  'Identidad y tema': 'tema modo oscuro claro',
  'Color de acento': 'color',
  'Almacenamiento y biblioteca': 'carpeta descargas música caché',
  'Actualizaciones': 'versión actualizar release',
  'Atajos': 'teclado combinaciones',
  'Herramientas, sesión y diagnóstico': 'youtube yt-dlp ffmpeg sesión cookies',
  'Control remoto (Stream Deck)': 'stream deck api',
  'Discord': 'presencia',
  'Ecualizador': 'eq bandas presets',
  'Sueño': 'temporizador dormir',
  'Reproducción': 'autoplay cola',
  'Música sin conexión': 'offline descargas',
  'Last.fm': 'scrobble historial',
  'Movimiento': 'animaciones reducir',
  'Acerca de': 'versión información licencia',
  'Servicios en línea': 'servicios en línea supabase jam modo local',
  'Transferir por QR':
      'qr red local lan pasar biblioteca dispositivo sincronizar',
};

/// Maps a section title to its settings tab; unlisted sections (tools and
/// diagnostics) fall into Advanced.
int _settingsTabOf(String title) => switch (title) {
  'Identidad y tema' || 'Color de acento' || 'Movimiento' => 0,
  'Reproducción' ||
  'Reproducción experimental' ||
  'Ecualizador' ||
  'Sueño' => 1,
  'Almacenamiento y biblioteca' ||
  'Vista de playlists' ||
  'Música sin conexión' => 2,
  'Cuenta' ||
  'Servicios en línea' ||
  'Transferir por QR' ||
  'Perfil' ||
  'Actualizaciones' ||
  'Last.fm' => 3,
  'Acerca de' => 5,
  _ => 4,
};

/// Settings composition: every section builder grouped by tab and rendered by
/// [SettingsLayout] with the active theme's titles, chips and cards.
class ShellSettingsPage extends StatelessWidget {
  const ShellSettingsPage({
    super.key,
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

  @override
  Widget build(BuildContext context) {
    final ctx = ShellSettingsContext(
      context: context,
      controller: controller,
      updates: updates,
      voice: voice,
      remote: remote,
      desktop: desktop,
      duvet: duvet,
      shortcuts: shortcuts,
      miniWindow: miniWindow,
      onSetMiniWindow: onSetMiniWindow,
      onManageDownloads: onManageDownloads,
      onSearch: onSearch,
      confirm: confirm,
    );
    final allSections = <SettingsSection>[
      profileSection(ctx),
      ?accountSection(ctx),
      onlineServicesSection(ctx),
      qrTransferSection(ctx),
      playlistViewSection(ctx),
      storageSection(ctx),
      updatesSection(ctx),
      ?lastfmSection(ctx),
      offlineSection(ctx),
      ?experimentalPlaybackSection(ctx),
      playbackSection(ctx),
      identityThemeSection(ctx),
      accentSection(ctx),
      ?discordSection(ctx),
      ?voiceSection(ctx),
      ?remoteControlSection(ctx),
      motionSection(ctx),
      ?miniPlayerSection(ctx),
      ?windowTraySection(ctx),
      equalizerSection(ctx),
      shortcutsSection(ctx),
      sleepSection(ctx),
      toolsSection(ctx),
      aboutSection(ctx),
    ];
    final modern = isModern(context);
    final brasa = isBrasa(context);
    return SettingsLayout(
      tabs: shellSettingsTabs,
      icons: const [
        Icons.palette_outlined,
        Icons.play_circle_outline,
        Icons.library_music_outlined,
        Icons.manage_accounts_outlined,
        Icons.tune_rounded,
        Icons.info_outline_rounded,
      ],
      descriptions: const [
        'Tema, modo, color de acento y movimiento.',
        'Ecualizador, sueño y autoplay.',
        'Carpetas, descargas y vista de playlists.',
        'Perfil, actualizaciones y Last.fm.',
        'Ventana, atajos, herramientas y diagnóstico.',
        'Versión de Aurora.',
      ],
      selected: selectedTab,
      onSelect: onSelectTab,
      sections: [
        for (final s in allSections)
          SettingsSection(
            title: s.title,
            subtitle: s.subtitle,
            tab: _settingsTabOf(s.title),
            keywords: _settingsKeywords[s.title] ?? '',
            builder: s.builder,
          ),
      ],
      expanded: expanded,
      openSerial: openSerial,
      sectionTitle: (title, subtitle) =>
          ShellSectionTitle(title: title, subtitle: subtitle),
      chip: (label, selected, onTap) =>
          ShellChip(label: label, selected: selected, onTap: onTap),
      card: (child, compact) => Padding(
        padding: EdgeInsets.only(bottom: brasa ? 16 : (modern ? 24 : 16)),
        child: brasa
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: Brasa.obsidian,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: Brasa.cardShadow,
                ),
                child: Material(type: MaterialType.transparency, child: child),
              )
            : modern
            ? ModernCard(
                padding: EdgeInsets.zero,
                child: Material(type: MaterialType.transparency, child: child),
              )
            : Material(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                child: child,
              ),
      ),
    );
  }
}
