/// Dueño: tema Modern.
///
/// Posee el reproductor completo (sección 4). Escritorio: ver
/// `modern_player_desktop.dart` (la cola y la Jam viven en el aside del shell).
/// Compacto: ver `modern_player_mobile.dart`.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/presentation/studio_transport.dart'
    show transportJamAudio;
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_player_desktop.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_player_mobile.dart';
import 'package:aurora_music/features/playback/presentation/player/player_theme.dart';

/// Modern: implementación de [PlayerTheme].
const PlayerTheme modernPlayer = ModernPlayerTheme();

class ModernPlayerTheme extends PlayerTheme {
  const ModernPlayerTheme();

  @override
  double get compactBreakpoint => 760;

  @override
  bool get rebuildsOnAudio => false;

  @override
  Widget buildLayout(
    BuildContext context,
    PlayerScope scope,
    Track? track,
    bool compact,
    BoxConstraints constraints,
  ) {
    if (compact) {
      return buildModernMobilePlayer(context, scope, track, constraints);
    }
    final c = scope.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        c.eq,
        if (scope.jam != null) scope.jam!,
      ]),
      builder: (context, _) {
        final shown = transportJamAudio(c, scope.jam)
            ? (c.nowTrack ?? track)
            : track;
        return ModernDesktopPlayer(
          scope: scope,
          track: shown,
          constraints: constraints,
        );
      },
    );
  }
}
