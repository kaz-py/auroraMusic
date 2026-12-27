/// Barras de escritorio del tema Modern.
///
/// Dueño: tema Modern. `StudioTitleBar`/`StudioSidebar` delegan aquí; el chrome
/// Modern usa directamente `ModernTopBar` y `ModernRail`.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/studio/presentation/studio_navigation.dart';
import 'package:aurora_music/features/shell/presentation/modern_rail.dart';
import 'package:aurora_music/features/shell/presentation/modern_top_bar.dart';

/// Barra superior Modern.
Widget modernTitleBar(
  StudioTitleBar bar,
  BuildContext context,
  BoxConstraints constraints,
  bool largeText,
) => ModernTopBar(
  onNavigate: bar.onNavigate,
  sessionText: bar.sessionText,
  activeSession: bar.activeSession,
  onSession: bar.onSession,
  searchController: bar.searchController,
  searchFocus: bar.searchFocus,
  onSearch: bar.onSearch,
  onSearchChanged: bar.onSearchChanged,
);

/// Sidebar Modern: el carril de iconos de los paneles.
Widget modernSidebar(StudioSidebar side, BuildContext context) => ModernRail(
  selected: side.selected,
  onNavigate: side.onNavigate,
  shortcuts: side.shortcuts,
  friendsBadge: side.friendsBadge,
  profileName: side.controller.profileName,
);
