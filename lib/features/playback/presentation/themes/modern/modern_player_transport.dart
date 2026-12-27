/// Transport row of the Modern desktop player: shuffle, previous, play (80 px,
/// accent outline), next, repeat, lyrics, equalizer and volume.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/shared/widgets/studio_symbols.dart';

/// Diameter of the play button.
const double kModernPlayDiameter = 80;

/// Width of the volume slider.
const double kModernVolumeWidth = 120;

class ModernPlayerTransport extends StatelessWidget {
  const ModernPlayerTransport({
    super.key,
    required this.state,
    required this.actions,
    required this.repeat,
    required this.onRepeat,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final RepeatMode repeat;
  final VoidCallback onRepeat;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 14,
      runSpacing: 8,
      children: [
        _Round(
          tip: state.shuffle ? 'Aleatorio (activado)' : 'Aleatorio',
          icon: Icons.shuffle_rounded,
          size: 48,
          color: state.shuffle ? c.accent : c.text2,
          onTap: state.canShuffle ? actions.toggleShuffle : null,
        ),
        _Round(
          tip: state.previousLabel(),
          icon: Icons.skip_previous_rounded,
          size: 56,
          iconSize: 26,
          color: c.text,
          onTap: state.hasPrevious ? actions.previous : null,
        ),
        _play(c),
        _Round(
          tip: state.nextLabel(),
          icon: state.jamVoteSkip
              ? Icons.how_to_vote_outlined
              : Icons.skip_next_rounded,
          size: 56,
          iconSize: 26,
          color: c.text,
          onTap: state.hasNext ? actions.next : null,
        ),
        _Round(
          tip: switch (repeat) {
            RepeatMode.off => 'Repetir',
            RepeatMode.all => 'Repetir la cola',
            RepeatMode.one => 'Repetir esta pista',
          },
          icon: repeat == RepeatMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          size: 48,
          color: repeat == RepeatMode.off ? c.text2 : c.accent,
          onTap: onRepeat,
        ),
        Container(
          width: 1,
          height: 28,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          color: c.border,
        ),
        _Round(
          tip: 'Letras a pantalla completa',
          icon: StudioSymbols.lyrics,
          size: 48,
          color: c.text2,
          onTap: state.lyricsAvailable ? actions.openLyrics : null,
        ),
        _Round(
          tip: state.equalizerAvailable
              ? 'Ecualizador'
              : 'Ecualizador no disponible',
          icon: StudioSymbols.equalizer,
          size: 48,
          color: state.equalizerActive ? c.accent : c.text2,
          onTap: state.equalizerAvailable ? actions.openEqualizer : null,
        ),
        _volume(c),
      ],
    );
  }

  Widget _play(Cristal c) {
    final on = state.canTogglePlay;
    final color = on ? c.accent : c.accent.withValues(alpha: .38);
    return Tooltip(
      message: state.buffering
          ? 'Cargando'
          : state.isPlaying
          ? 'Pausar'
          : 'Reproducir',
      child: Material(
        color: Colors.transparent,
        shape: CircleBorder(side: BorderSide(color: color)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: on ? actions.togglePlay : null,
          child: SizedBox.square(
            dimension: kModernPlayDiameter,
            child: Center(
              child: state.buffering
                  ? SizedBox.square(
                      dimension: 30,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: c.accent,
                      ),
                    )
                  : Icon(
                      state.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 38,
                      color: color,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _volume(Cristal c) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(width: 6),
      IconButton(
        tooltip: state.muted ? 'Quitar silencio' : 'Silenciar',
        color: c.text2,
        onPressed: state.canSetVolume ? actions.toggleMute : null,
        icon: Icon(
          state.muted
              ? Icons.volume_off_rounded
              : state.volume < .5
              ? Icons.volume_down_rounded
              : StudioSymbols.volumeUp,
          size: 20,
        ),
      ),
      SizedBox(
        width: kModernVolumeWidth,
        child: SliderTheme(
          data: SliderThemeData(
            trackHeight: 3,
            activeTrackColor: c.accent,
            inactiveTrackColor: c.text3.withValues(alpha: .4),
            thumbColor: c.accent,
            overlayColor: c.accent.withValues(alpha: .12),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
          ),
          child: Slider(
            semanticFormatterCallback: (v) =>
                'Volumen ${(v * 100).round()} por ciento',
            value: state.volume.clamp(0.0, 1.0),
            onChanged: state.canSetVolume ? actions.setVolume : null,
          ),
        ),
      ),
    ],
  );
}

/// Round icon button with no fill.
class _Round extends StatelessWidget {
  const _Round({
    required this.tip,
    required this.icon,
    required this.size,
    required this.color,
    required this.onTap,
    this.iconSize = 20,
  });

  final String tip;
  final IconData icon;
  final double size, iconSize;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tip,
    onPressed: onTap,
    color: color,
    style: IconButton.styleFrom(
      fixedSize: Size.square(size),
      minimumSize: Size.square(size),
      padding: EdgeInsets.zero,
    ),
    icon: Icon(icon, size: iconSize),
  );
}
