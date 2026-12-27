import 'dart:async';

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/song_card.dart';
import 'package:aurora_music/features/playback/presentation/themes/atelier/atelier_mini_player.dart';
import 'package:aurora_music/features/playback/presentation/themes/brasa/brasa_mini_player.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_gestures.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_theme.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_mini_player.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_v2.dart';

export 'package:aurora_music/features/playback/presentation/mini_player/mini_player_desktop_controls.dart'
    show MiniPlayerDesktopControls;
export 'package:aurora_music/features/playback/presentation/mini_player/mini_player_gestures.dart'
    show MiniPlayerGestures;
export 'package:aurora_music/shared/widgets/mini_player_model.dart'
    show MiniPlayerActions, MiniPlayerQueueEntry, MiniPlayerState, MuteMemory;
export 'package:aurora_music/features/playback/presentation/mini_player/mini_player_theme.dart'
    show MiniPlayerBuilder, MiniPlayerTheme;

/// Registro por `AppController.themeKind`. Cada tema vive en su archivo.
const Map<String, MiniPlayerTheme> miniPlayerThemes = {
  'atelier': atelierMiniPlayer,
  'modern': modernMiniPlayer,
  'brasa': brasaMiniPlayer,
  'slush': slushMiniPlayerV2,
};

/// Dónde se monta el host en el shell.
enum MiniPlayerPlacement {
  /// Final de la columna del cuerpo (móvil: sobre la navegación; con carril:
  /// al pie del contenido).
  body,

  /// Dentro de la zona inferior de Slush en móvil (`SlushBottomBar.mini`).
  bottomBar,
}

/// Decides whether the floating mini player is hidden for the active theme
/// [kind] (e.g. when the theme draws its own player in a sidebar).
typedef MiniPlayerSuppressor =
    bool Function(BuildContext context, String kind, {required bool rail});

/// Mini reproductor: elige el tema, decide si se ve y a qué altura va.
///
/// El shell monta dos hosts (uno por [MiniPlayerPlacement]); [placementFor]
/// decide cuál dibuja, así que solo uno ocupa espacio. Como va en flujo
/// (columna del cuerpo o zona inferior), el shell reserva su altura sin
/// medir nada.
///
/// Visibilidad: oculto sin pista y en la sección 4 (reproductor completo). Con Jam se ve el mismo mini
/// del tema: el estado ya limita «anterior», «siguiente» y reproducir según los
/// permisos de la Jam.
class MiniPlayerHost extends StatelessWidget {
  const MiniPlayerHost({
    super.key,
    required this.controller,
    required this.section,
    required this.rail,
    required this.placement,
    required this.onOpenPlayer,
    required this.onTogglePlay,
    this.jam,
    this.onOpenQueue,
    this.onOpenLyrics,
    this.onOpenMini,
    this.onOpenJam,
    this.mute,
    this.themes = miniPlayerThemes,
    this.suppressFor,
  });

  final AppController controller;

  /// Sección activa del shell (4 = reproductor completo).
  final int section;

  /// Diseño con carril lateral (ancho ≥ 600).
  final bool rail;
  final MiniPlayerPlacement placement;

  /// Abrir el reproductor completo (sección 4).
  final VoidCallback onOpenPlayer;

  /// Alternar reproducción (con el manejo de errores de Jam del shell).
  final VoidCallback onTogglePlay;
  final JamController? jam;

  /// Sección de cola (5) y letras (el diálogo del transporte); el shell los
  /// pasa. Sin ellos las acciones no hacen nada.
  final VoidCallback? onOpenQueue, onOpenLyrics;

  /// Modo mini (ventana compacta, solo Windows): entrada del menú de la
  /// canción. `null`: no hay ventana que reducir.
  final VoidCallback? onOpenMini;

  /// Jam page (section 9).
  final VoidCallback? onOpenJam;

  /// Memoria de silencio compartida con el atajo del shell.
  final MuteMemory? mute;

  final Map<String, MiniPlayerTheme> themes;

  /// Lets a theme hide the floating capsule when it draws its own player
  /// elsewhere (e.g. in a sidebar). Receives the active theme key and the
  /// [rail] flag; `null` (the default) never suppresses.
  final MiniPlayerSuppressor? suppressFor;

  /// Clave del tema vigente según el `ThemeData` activo.
  static String kindOf(BuildContext context) => themeKindOf(context).name;

  /// Reglas de los temas nuevos.
  static bool isVisible({required bool hasTrack, required int section}) =>
      hasTrack && section != 4 && section != 6;

  /// Slush en móvil lleva el mini dentro de su barra inferior (también con
  /// Jam); el resto, en el cuerpo.
  static MiniPlayerPlacement placementFor({
    required bool slush,
    required bool rail,
  }) =>
      slush && !rail ? MiniPlayerPlacement.bottomBar : MiniPlayerPlacement.body;

  /// Altura mínima de la barra: 56 en móvil, 64 con carril, crece hasta ×1,5
  /// con el tamaño de texto (por encima el contenido se recorta con puntos,
  /// nunca desborda). Cumple el táctil de 44 con holgura.
  static double heightFor(BuildContext context, {required bool wide}) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    return (wide ? 64.0 : 56.0) * scale;
  }

  @override
  Widget build(BuildContext context) {
    final kind = kindOf(context);
    final theme = themes[kind] ?? themes['atelier']!;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.eq, ?jam]),
      builder: (context, _) {
        final c = controller;
        final slush = kind == 'slush';
        final mine = placementFor(slush: slush, rail: rail);
        if (mine != placement) return const SizedBox.shrink();
        if (suppressFor?.call(context, kind, rail: rail) ?? false) {
          return const SizedBox.shrink();
        }

        final openVinyl = onOpenPlayer;
        final state = MiniPlayerState.fromController(c, jam: jam);

        if (!isVisible(hasTrack: state.hasTrack, section: section)) {
          return const SizedBox.shrink();
        }
        final track = state.track!;
        // Con carril (escritorio) solo la portada y el título abren el menú
        // de la canción (compartir, enviar a un amigo, añadir a una lista…); el
        // resto de la barra no responde al clic y el modo Vinilo queda como
        // entrada del menú. En móvil el toque sobre la barra lleva al
        // reproductor.
        final actions = _actions(
          context,
          c,
          openVinyl,
          openMenu: rail
              ? (at) => _openSongMenu(
                  context,
                  c,
                  track,
                  at,
                  openVinyl,
                  onOpenMini,
                  onOpenQueue,
                )
              : null,
        );

        return MiniPlayerGestures(
          actions: actions,
          hasNext: state.hasNext,
          hasPrevious: state.hasPrevious,
          tapOpens: !rail,
          onLongPress: rail
              ? null
              : (at) => _openSongMenu(
                  context,
                  c,
                  track,
                  at,
                  openVinyl,
                  onOpenMini,
                  onOpenQueue,
                ),
          semanticsLabel: 'Mini reproductor: ${track.title}, ${track.artist}',
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: heightFor(context, wide: rail),
            ),
            child: theme.build(context, state, actions, wide: rail),
          ),
        );
      },
    );
  }

  MiniPlayerActions _actions(
    BuildContext context,
    AppController c,
    VoidCallback openPlayer, {
    ValueChanged<Offset>? openMenu,
  }) => MiniPlayerActions.forController(
    c,
    jam: jam,
    openPlayer: openPlayer,
    togglePlay: onTogglePlay,
    mute: mute,
    openQueue: onOpenQueue,
    openLyrics: onOpenLyrics,
    openMini: onOpenMini,
    openMenu: openMenu,
    openEqualizer: equalizerOpener(context, c),
    openJam: onOpenJam,
  );
}

void _openSongMenu(
  BuildContext context,
  AppController c,
  Track track,
  Offset at,
  VoidCallback openVinyl,
  VoidCallback? openMini,
  VoidCallback? openQueue,
) => unawaited(
  showSongCard(
    context,
    c,
    track,
    at,
    extras: [
      (label: 'Abrir Modo Vinilo', icon: Icons.album_outlined, run: openVinyl),
      if (openMini != null)
        (
          label: 'Abrir el mini reproductor',
          icon: Icons.picture_in_picture_alt_rounded,
          run: openMini,
        ),
    ],
    openQueue: openQueue,
  ),
);
