import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/updater/application/update_controller.dart';
import 'package:aurora_music/features/updater/presentation/update_ui.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/floating_player_scope.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_host.dart';
import 'package:aurora_music/features/shell/presentation/panel_visibility.dart';
import 'package:aurora_music/features/shell/presentation/shell_chrome.dart';

/// Builds a [ShellScope] for the given breakpoints.
typedef ShellScopeBuilder =
    ShellScope Function(
      ShellChrome chrome, {
      required bool rail,
      required bool wide,
      required bool desktop,
    });

/// Builds the page area once the chrome and scope are known.
typedef ShellContentBuilder =
    Widget Function(BuildContext context, ShellChrome chrome, ShellScope scope);

/// Chrome + panels + content frame of the shell: Everything except the page
/// content itself, which arrives through [contentBuilder].
class ShellFrame extends StatelessWidget {
  const ShellFrame({
    super.key,
    required this.controller,
    required this.panels,
    required this.updates,
    required this.scopeBuilder,
    required this.contentBuilder,
    required this.miniPlayerBuilder,
  });

  final AppController controller;
  final ShellPanels panels;
  final UpdateController updates;
  final ShellScopeBuilder scopeBuilder;
  final ShellContentBuilder contentBuilder;
  final Widget Function(bool rail, MiniPlayerPlacement placement)
  miniPlayerBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final c = controller;
      final wide = size.maxWidth >= 900;
      final desktop = size.maxWidth >= 1200;
      final rail = size.maxWidth >= 600;
      final chrome = shellChromeFor(themeKindOf(context));
      final scope = scopeBuilder(
        chrome,
        rail: rail,
        wide: wide,
        desktop: desktop,
      );
      final topBar = chrome.topBar(context, scope);
      final sidebar = rail ? chrome.sidebar(context, scope) : null;
      final header = chrome.header(context, scope);
      final aside = chrome.aside(context, scope);
      final sidebarSeam = sidebar != null && chrome.sidebarCollapsible(scope);
      final motion = c.reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 220);
      final content = contentBuilder(context, chrome, scope);
      return Scaffold(
        body: chrome.backdrop(
          context,
          scope,
          SafeArea(
            child: () {
              final leading = <Widget>[
                if (sidebar != null)
                  AnimatedSize(
                    duration: motion,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.centerLeft,
                    child: sidebar,
                  ),
                if (sidebarSeam)
                  PanelSeam(
                    side: PanelSide.left,
                    open: !panels.sidebarCollapsed,
                    shortcutLabel: scope.shortcuts.labelOf(
                      ShortcutId.toggleSidebar,
                    ),
                    onToggle: () => panels.toggle(PanelSide.left),
                  ),
              ];
              final pages = <Widget>[
                Expanded(
                  child: Column(
                    children: [
                      ?header,
                      if (!c.ready || c.busy)
                        const LinearProgressIndicator(minHeight: 2),
                      if (c.error != null) chrome.errorBanner(context, scope),
                      UpdateBanner(
                        controller: updates,
                        isPlaying: () => c.audio.isPlaying,
                      ),
                      Expanded(
                        child: aside != null && panels.asideHidden
                            ? _withReveal(context, chrome, scope, content)
                            : chrome.contentFrame(context, scope, content),
                      ),
                    ],
                  ),
                ),
                if (aside != null) ...[
                  if (chrome.asideSeam)
                    PanelSeam(
                      side: PanelSide.right,
                      open: !panels.asideHidden,
                      shortcutLabel: scope.shortcuts.labelOf(
                        ShortcutId.toggleAside,
                      ),
                      onToggle: () => panels.toggle(PanelSide.right),
                    ),
                  AnimatedSize(
                    duration: motion,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.centerLeft,
                    child: panels.asideHidden
                        ? const SizedBox(width: 0)
                        : aside,
                  ),
                ],
              ];
              final player = miniPlayerBuilder(rail, MiniPlayerPlacement.body);
              final floating = chrome.playerOverContent(scope);
              final fade = floating ? chrome.playerFade(context, scope) : null;
              Widget stacked(Widget body) => floating
                  ? Stack(
                      children: [
                        Positioned.fill(child: body),
                        if (fade != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: IgnorePointer(child: fade),
                          ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: FloatingPlayerScope(child: player),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: body),
                        player,
                      ],
                    );
              if (sidebar != null && chrome.topBarBesideSidebar) {
                return Row(
                  children: [
                    ...leading,
                    Expanded(
                      child: Column(
                        children: [
                          ?topBar,
                          Expanded(child: stacked(Row(children: pages))),
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  ?topBar,
                  Expanded(
                    child: stacked(Row(children: [...leading, ...pages])),
                  ),
                ],
              );
            }(),
          ),
        ),
        bottomNavigationBar: rail
            ? null
            : chrome.bottomNavigation(context, scope),
      );
    },
  );

  /// Page with the theme's button that brings the hidden right panel back.
  Widget _withReveal(
    BuildContext context,
    ShellChrome chrome,
    ShellScope scope,
    Widget content,
  ) {
    final page = chrome.contentFrame(context, scope, content);
    final reveal = chrome.asideReveal(context, scope);
    if (reveal == null) return page;
    return Stack(
      children: [
        Positioned.fill(child: page),
        Positioned(top: 24, right: 48, child: reveal),
      ],
    );
  }
}
