import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/shared/widgets/studio_symbols.dart';

String _hint(String? shortcut) => shortcut == null ? '' : ' ($shortcut)';

/// Does a Jam's audio own playback? With a Jam, track and permissions come
/// from the session.
bool transportJamAudio(AppController c, JamController? jam) =>
    jam != null && jam.active && c.jamPlaybackActive;

/// Transport buttons shared by the bottom bar and the lyrics panel: both apply
/// the same rules (queue, shuffle, Jam, permissions). The parent rebuilds with
/// the controller and the Jam.
class TransportPlayButton extends StatelessWidget {
  const TransportPlayButton({
    super.key,
    required this.controller,
    this.jam,
    this.shortcut,
  });
  final AppController controller;
  final JamController? jam;
  final String? shortcut;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final colors = Theme.of(context).colorScheme;
    final j = jam;
    final jamAudio = transportJamAudio(c, jam);
    final enabled = jamAudio ? j!.canPause : c.currentTrack != null;
    if (isModern(context) || isBrasa(context)) {
      final brasa = isBrasa(context);
      final tip = jamAudio && !enabled
          ? 'Lo controla ${j!.hostName}'
          : '${c.audio.isPlaying ? 'Pausar' : 'Reproducir'}${_hint(shortcut)}';
      return Tooltip(
        message: tip,
        child: SizedBox.square(
          dimension: isSlush(context) ? SlushControl.touch : 40,
          child: Material(
            color: enabled
                ? (brasa
                      ? Brasa.cream
                      : isSlush(context)
                      ? context.slush.ink
                      : Tracky.mint)
                : colors.surfaceContainerHigh,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: !enabled
                  ? null
                  : jamAudio
                  ? j!.togglePlayback
                  : c.togglePlayback,
              child: c.busy && !jamAudio
                  ? Padding(
                      padding: const EdgeInsets.all(11),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: brasa
                            ? Colors.black
                            : isSlush(context)
                            ? context.slush.paper
                            : Tracky.navy,
                      ),
                    )
                  : Icon(
                      c.audio.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: enabled
                          ? (brasa
                                ? Colors.black
                                : isSlush(context)
                                ? context.slush.paper
                                : Tracky.navy)
                          : colors.outline,
                      size: brasa ? 22 : 24,
                    ),
            ),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: enabled ? colors.primaryContainer : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(2, 3))],
      ),
      child: IconButton(
        tooltip: jamAudio && !enabled
            ? 'Lo controla ${j!.hostName}'
            : '${c.audio.isPlaying ? 'Pausar' : 'Reproducir'}${_hint(shortcut)}',
        onPressed: !enabled
            ? null
            : jamAudio
            ? j!.togglePlayback
            : c.togglePlayback,
        icon: c.busy && !jamAudio
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                c.audio.isPlaying
                    ? StudioSymbols.pause
                    : StudioSymbols.playArrow,
                color: enabled ? colors.onPrimaryContainer : colors.outline,
                size: 22,
              ),
      ),
    );
  }
}

class TransportNextButton extends StatelessWidget {
  const TransportNextButton({
    super.key,
    required this.controller,
    this.jam,
    this.size = 18,
    this.shortcut,
    this.hasTrack,
  });
  final AppController controller;
  final JamController? jam;
  final double size;
  final String? shortcut;
  // With Jam audio the track comes from the session, not the controller.
  final bool? hasTrack;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final hasTrack = this.hasTrack ?? c.currentTrack != null;
    final j = jam;
    if (!transportJamAudio(c, jam)) {
      return IconButton(
        tooltip: 'Siguiente${_hint(shortcut)}',
        onPressed: hasTrack ? c.next : null,
        icon: Icon(StudioSymbols.skipNext, size: size),
      );
    }
    final votes = j!.service.rules.votes;
    return IconButton(
      tooltip: j.canSkip
          ? 'Siguiente${_hint(shortcut)}'
          : votes
          ? 'Votar para saltar'
          : 'Lo controla ${j.hostName}',
      onPressed: !hasTrack || (!j.canSkip && !votes)
          ? null
          : j.canSkip
          ? j.next
          : j.service.voteSkip,
      icon: Icon(
        j.canSkip ? StudioSymbols.skipNext : Icons.how_to_vote_outlined,
        size: size,
      ),
    );
  }
}

class TransportPreviousButton extends StatelessWidget {
  const TransportPreviousButton({
    super.key,
    required this.controller,
    this.jam,
    this.size = 18,
    this.shortcut,
  });
  final AppController controller;
  final JamController? jam;
  final double size;
  final String? shortcut;
  @override
  Widget build(BuildContext context) {
    final off =
        controller.currentTrack == null || transportJamAudio(controller, jam);
    return IconButton(
      tooltip: transportJamAudio(controller, jam)
          ? 'No disponible en una Jam'
          : 'Anterior${_hint(shortcut)}',
      onPressed: off ? null : controller.previous,
      icon: Icon(StudioSymbols.skipPrevious, size: size),
    );
  }
}

/// Shared message for the button and the overflow menu.
String _eqTooltip(AppController c, String? shortcut) {
  if (!c.eq.supported) {
    return 'Ecualizador no disponible: este dispositivo no lo admite';
  }
  return 'Ecualizador${c.eq.active ? ' (activo)' : ''}${_hint(shortcut)}';
}

/// Playback-bar equalizer button: opens the shared panel in a sheet without
/// leaving the current screen. Each listener has their own.
class TransportEqualizerButton extends StatelessWidget {
  const TransportEqualizerButton({
    super.key,
    required this.controller,
    this.shortcut,
    this.size = 18,
  });
  final AppController controller;
  final String? shortcut;
  final double size;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller.eq,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final eq = controller.eq;
      return IconButton(
        tooltip: _eqTooltip(controller, shortcut),
        onPressed: eq.supported
            ? () => showEqualizerSheet(context, controller)
            : null,
        icon: Icon(
          StudioSymbols.equalizer,
          size: size,
          color: eq.active ? colors.primaryContainer : null,
        ),
      );
    },
  );
}

/// "More actions" menu for narrow bars: carries the equalizer when its button
/// does not fit.
class TransportOverflowMenu extends StatelessWidget {
  const TransportOverflowMenu({
    super.key,
    required this.controller,
    this.shortcut,
    this.onStartJam,
  });
  final AppController controller;
  final String? shortcut;

  /// When non-null, offers "Iniciar una Jam" in the menu.
  final VoidCallback? onStartJam;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller.eq,
    builder: (context, _) => PopupMenuButton<void>(
      tooltip: 'Más acciones',
      icon: const Icon(Icons.more_vert),
      itemBuilder: (_) => [
        PopupMenuItem<void>(
          enabled: controller.eq.supported,
          onTap: () => showEqualizerSheet(context, controller),
          child: Row(
            children: [
              Icon(
                StudioSymbols.equalizer,
                size: 20,
                color: controller.eq.active
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(_eqTooltip(controller, shortcut))),
            ],
          ),
        ),
        if (onStartJam != null)
          PopupMenuItem<void>(
            onTap: onStartJam,
            child: const Row(
              children: [
                Icon(StudioSymbols.groups, size: 20),
                SizedBox(width: 12),
                Expanded(child: Text('Iniciar una Jam')),
              ],
            ),
          ),
      ],
    ),
  );
}
