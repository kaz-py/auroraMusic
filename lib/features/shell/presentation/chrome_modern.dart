import 'package:flutter/material.dart';

import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/theme/modern_shell_aura.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/features/shell/presentation/right_panel/modern_aside_panel.dart';
import 'package:aurora_music/features/shell/presentation/modern_header.dart';
import 'package:aurora_music/features/shell/presentation/modern_mobile_nav.dart';
import 'package:aurora_music/features/shell/presentation/modern_rail.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_host.dart';
import 'package:aurora_music/features/shell/presentation/shell_sections.dart';
import 'package:aurora_music/features/shell/presentation/modern_top_bar.dart';
import 'package:aurora_music/features/shell/presentation/shell_chrome.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';

/// Downloads, Settings, DJ, Jam, the equalizer, Artists, Studio and the
/// Spotify import draw their own heading.
const _boardPages = [
  3,
  7,
  8,
  9,
  11,
  12,
  13,
  studioSection,
  spotifyImportSection,
];

/// The player and mixer boards have no floating capsule.
const _fullHeightPages = [4, studioSection];

/// Pages whose scroll end already clears the floating player.
const _selfPadded = [0, 1, 2, 3, 7, 8, 9, 11, 12, 13, spotifyImportSection];

const _fadeHeight = 220.0;

bool _suppressInStudio(
  BuildContext context,
  String kind, {
  required bool rail,
}) => rail && ShellNav.maybeOf(context)?.section == studioSection;

/// Dueño: tema Modern. Chrome del shell: barra de título, sidebar, panel
/// lateral, cabecera, aviso de error, navegación móvil y ancho máximo del
/// contenido.
const modernChrome = ModernChrome();

class ModernChrome extends ShellChrome {
  const ModernChrome();

  @override
  Widget? topBar(BuildContext context, ShellScope scope) {
    if (!(scope.rail || WindowControls.supported)) return null;
    return MouseOnlyRegion(
      child: ModernTopBar(
        onNavigate: scope.onNavigate,
        // La página Buscar lleva su propio campo (comparte el foco).
        searchController: scope.rail && scope.section != 1
            ? scope.searchController
            : null,
        searchFocus: scope.searchFocus,
        onSearch: scope.onSearch,
        onSearchChanged: scope.onSearchChanged,
        searchHint: modernShortcutText(scope.shortcuts, ShortcutId.searchFocus),
        sessionText: scope.jamOn
            ? 'JAM · ${scope.jam!.peopleCount} ${scope.jam!.peopleCount == 1 ? 'PERSONA' : 'PERSONAS'} · ${scope.jam!.roleLabel.toUpperCase()}'
            : 'Jam',
        activeSession: scope.jamOn,
        onBack: scope.onBack,
        onForward: scope.onForward,
        canGoBack: scope.canGoBack,
        canGoForward: scope.canGoForward,
        onSession: scope.jamOn ? scope.onOpenJamPanel : scope.onStartJam,
      ),
    );
  }

  @override
  bool get topBarBesideSidebar => true;

  @override
  bool playerOverContent(ShellScope shell) =>
      shell.rail && !_fullHeightPages.contains(shell.section);

  /// Fade of the boards under the floating player.
  @override
  Widget? playerFade(BuildContext context, ShellScope shell) {
    if (shell.controller.nowTrack == null) return null;
    final canvas = Cristal.of(context).canvas;
    return Container(
      height: _fadeHeight,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [canvas.withValues(alpha: 0), canvas],
          stops: const [0, .7],
        ),
      ),
    );
  }

  @override
  MiniPlayerSuppressor? get miniPlayerSuppressor => _suppressInStudio;

  @override
  Widget backdrop(BuildContext context, ShellScope scope, Widget child) =>
      ListenableBuilder(
        listenable: scope.controller,
        builder: (context, _) => ModernShellAura(
          track: scope.controller.nowTrack,
          layout: scope.rail
              ? ModernAuraLayout.ofSection(scope.section)
              : ModernAuraLayout.phone,
          child: child,
        ),
      );

  @override
  Widget? sectionOverride(
    BuildContext context,
    ShellScope scope,
    int section,
  ) => section == 13
      ? EqualizerPanel(controller: scope.controller, fullPage: true)
      : null;

  @override
  Widget? sidebar(BuildContext context, ShellScope scope) {
    if (!scope.rail) return null;
    final c = scope.controller;
    return ModernRail(
      selected: scope.section,
      onNavigate: scope.onNavigate,
      shortcuts: scope.shortcuts,
      friendsBadge: scope.friendsBadge,
      avatar: scope.avatar,
      profileName: c.accounts?.profile?.username ?? c.profileName,
      onProfile: scope.onProfile,
    );
  }

  /// The boards only have the rail.
  @override
  bool sidebarCollapsible(ShellScope scope) => false;

  /// Only the player board has a right panel.
  @override
  Widget? aside(BuildContext context, ShellScope scope) =>
      scope.desktop && scope.section == 4 ? ModernAside(scope: scope) : null;

  @override
  bool get asideSeam => false;

  @override
  Widget? asideReveal(BuildContext context, ShellScope scope) {
    final toggle = scope.onToggleAside;
    if (toggle == null) return null;
    return ModernAsideReveal(
      onTap: toggle,
      shortcut: scope.shortcuts.labelOf(ShortcutId.toggleAside),
    );
  }

  @override
  Widget? header(BuildContext context, ShellScope scope) {
    // El reproductor (4) dibuja su propia cabecera.
    if (scope.section == 4) return null;
    // The library, Settings, DJ and Jam pages draw their own title.
    if (scope.section == 2 || _boardPages.contains(scope.section)) return null;
    if (!scope.rail) {
      return scope.section == 0 && scope.playlist == null
          ? ModernGreetingHeader(scope: scope)
          : ModernPageHeader(scope: scope);
    }
    return scope.wide && scope.section == 0
        ? null
        : ModernPageHeader(scope: scope);
  }

  @override
  Widget errorBanner(BuildContext context, ShellScope scope) =>
      ModernGlassBanner(
        message: scope.controller.error!,
        onClose: scope.controller.clearError,
      );

  @override
  Widget bottomNavigation(BuildContext context, ShellScope scope) =>
      // El reproductor móvil (4) ocupa toda la pantalla, sin barra inferior.
      scope.section == 4
      ? const SizedBox.shrink()
      : ModernBottomNav(scope: scope);

  @override
  Widget contentFrame(BuildContext context, ShellScope scope, Widget child) {
    final framed = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: const [4, 5, 9].contains(scope.section)
              ? double.infinity
              : 1600,
        ),
        child: child,
      ),
    );
    // Pages without their own scroll clearance end above the player.
    final covered =
        playerOverContent(scope) &&
        scope.controller.nowTrack != null &&
        !_selfPadded.contains(scope.section);
    return Padding(
      padding: EdgeInsets.only(bottom: covered ? kModernPlayerClearance : 0),
      child: framed,
    );
  }
}
