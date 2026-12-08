import 'package:flutter/material.dart';

import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_skin.dart';
import 'package:aurora_music/features/studio/presentation/studio_waveform.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';

/// One deck: artwork, track, waveform, tempo, transport, gain and 3-band EQ.
class StudioDeckPanel extends StatelessWidget {
  const StudioDeckPanel({
    super.key,
    required this.controller,
    required this.deck,
    required this.skin,
  });

  final StudioController controller;
  final MixerDeck deck;
  final StudioSkin skin;

  String get _label => deck == MixerDeck.a ? 'A' : 'B';

  @override
  Widget build(BuildContext context) {
    final state = controller.deckState(deck);
    final track = controller.trackFor(deck);
    final duration =
        state?.durationSecs ?? track?.duration.inSeconds.toDouble() ?? 0.0;
    final position = state?.positionSecs ?? 0;
    final cue = state?.cueSecs ?? 0;
    final bpm = state?.bpm;
    final gain = state?.gainDb ?? 0;
    final tempo = controller.tempoPercent(deck);
    return Container(
      key: ValueKey('studio-deck-${_label.toLowerCase()}'),
      padding: const EdgeInsets.all(14),
      decoration: skin.panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _DeckBadge(letter: _label, skin: skin),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track?.title ?? 'Sin pista cargada',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: skin.title(16),
                    ),
                    Text(
                      track?.artist ?? 'Elige una canción abajo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: skin.label(11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (track != null)
                SizedBox.square(
                  dimension: 54,
                  child: Artwork(
                    track: track,
                    artworkContext: ArtworkContext.thumbnailDetail,
                    radius: skin.radius.topLeft.x,
                  ),
                )
              else
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: skin.well,
                    borderRadius: skin.radius,
                    border: Border.all(color: skin.border),
                  ),
                  child: Icon(
                    Icons.music_note_rounded,
                    color: skin.muted,
                    size: 24,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          StudioWaveform(
            points: controller.waveformFor(deck),
            positionSecs: position,
            durationSecs: duration,
            cueSecs: cue,
            skin: skin,
            onSeek: (position) => controller.seek(deck, position),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                studioTime(Duration(seconds: position.round())),
                style: skin.mono(11),
              ),
              Text(' / ', style: skin.mono(11, color: skin.muted)),
              Text(
                studioTime(Duration(seconds: duration.round())),
                style: skin.mono(11, color: skin.muted),
              ),
              const Spacer(),
              _Metric(
                label: 'BPM',
                value: bpm == null ? '—' : bpm.toStringAsFixed(1),
                skin: skin,
              ),
            ],
          ),
          const SizedBox(height: 4),
          _SliderLine(
            label: 'TEMPO',
            value: tempo.clamp(-8.0, 8.0),
            min: -8,
            max: 8,
            divisions: 32,
            display: '${tempo > 0 ? '+' : ''}${tempo.toStringAsFixed(1)} %',
            skin: skin,
            onChanged: (value) => controller.setTempoPercent(deck, value),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _TransportButton(
                label: controller.isPlaying(deck) ? 'PAUSA' : 'PLAY',
                icon: controller.isPlaying(deck)
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                active: controller.isPlaying(deck),
                skin: skin,
                onTap: () => controller.togglePlay(deck),
              ),
              _TransportButton(
                label: 'CUE',
                icon: Icons.skip_previous_rounded,
                skin: skin,
                onTap: () => controller.jumpToCue(deck),
              ),
              _TransportButton(
                label: 'SET',
                icon: Icons.flag_outlined,
                skin: skin,
                onTap: () => controller.setCue(deck),
              ),
              _TransportButton(
                label: 'SYNC',
                icon: Icons.sync,
                skin: skin,
                onTap: () => controller.sync(deck),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _SliderLine(
            label: 'GANANCIA',
            value: gain.clamp(
              StudioController.minGainDb,
              StudioController.maxGainDb,
            ),
            min: StudioController.minGainDb,
            max: StudioController.maxGainDb,
            divisions: 48,
            display: '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(1)} dB',
            skin: skin,
            onChanged: (value) => controller.setGainDb(deck, value),
          ),
          Divider(height: 18, color: skin.border),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final band in MixerEqBand.values)
                Expanded(
                  child: _EqBandColumn(
                    label: switch (band) {
                      MixerEqBand.low => 'BAJOS',
                      MixerEqBand.mid => 'MEDIOS',
                      MixerEqBand.high => 'ALTOS',
                    },
                    value: controller.eqGain(deck, band),
                    killed: controller.kill(deck, band),
                    skin: skin,
                    onChanged: (value) => controller.setEq(deck, band, value),
                    onKill: () => controller.toggleKill(deck, band),
                  ),
                ),
            ],
          ),
          if (controller.isLoading(deck))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: skin.accent,
                backgroundColor: skin.well,
              ),
            ),
          if (state?.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                state!.error!,
                style: skin.label(10, color: skin.live),
              ),
            ),
        ],
      ),
    );
  }
}

class _DeckBadge extends StatelessWidget {
  const _DeckBadge({required this.letter, required this.skin});
  final String letter;
  final StudioSkin skin;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: skin.accent, borderRadius: skin.radius),
    child: Text(letter, style: skin.title(20).copyWith(color: skin.onAccent)),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.skin});
  final String label;
  final String value;
  final StudioSkin skin;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: skin.label(9, weight: FontWeight.w700)),
      const SizedBox(width: 5),
      Text(value, style: skin.mono(12)),
    ],
  );
}

class _SliderLine extends StatelessWidget {
  const _SliderLine({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.skin,
    required this.onChanged,
  });
  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final StudioSkin skin;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 62,
        child: Text(label, style: skin.label(9, weight: FontWeight.w700)),
      ),
      Expanded(
        child: SliderTheme(
          data: _sliderTheme(context, skin),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
            semanticFormatterCallback: (_) => '$label $display',
          ),
        ),
      ),
      SizedBox(
        width: 68,
        child: Text(display, textAlign: TextAlign.right, style: skin.mono(10)),
      ),
    ],
  );
}

class _EqBandColumn extends StatelessWidget {
  const _EqBandColumn({
    required this.label,
    required this.value,
    required this.killed,
    required this.skin,
    required this.onChanged,
    required this.onKill,
  });
  final String label;
  final double value;
  final bool killed;
  final StudioSkin skin;
  final ValueChanged<double> onChanged;
  final VoidCallback onKill;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: skin.label(8, weight: FontWeight.w700)),
      SliderTheme(
        data: _sliderTheme(context, skin),
        child: Slider(
          value: value.clamp(
            StudioController.minGainDb,
            StudioController.maxGainDb,
          ),
          min: StudioController.minGainDb,
          max: StudioController.maxGainDb,
          divisions: 24,
          onChanged: onChanged,
          semanticFormatterCallback: (_) =>
              '$label ${value.toStringAsFixed(1)} decibelios',
        ),
      ),
      Text(
        '${value > 0 ? '+' : ''}${value.toStringAsFixed(1)}',
        style: skin.mono(9),
      ),
      const SizedBox(height: 2),
      InkWell(
        onTap: onKill,
        borderRadius: skin.radius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: killed ? skin.live : null,
            border: Border.all(color: killed ? skin.live : skin.border),
            borderRadius: skin.radius,
          ),
          child: Text(
            killed ? 'KILL' : 'ON',
            style: skin.label(
              8,
              weight: FontWeight.w800,
              color: killed ? skin.onAccent : skin.muted,
            ),
          ),
        ),
      ),
    ],
  );
}

class _TransportButton extends StatelessWidget {
  const _TransportButton({
    required this.label,
    required this.icon,
    required this.skin,
    required this.onTap,
    this.active = false,
  });
  final String label;
  final IconData icon;
  final StudioSkin skin;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: skin.radius,
    child: Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: active ? skin.accent : null,
        border: Border.all(color: active ? skin.accent : skin.border),
        borderRadius: skin.radius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: active ? skin.onAccent : skin.ink),
          const SizedBox(width: 4),
          Text(
            label,
            style: skin.label(
              10,
              weight: FontWeight.w800,
              color: active ? skin.onAccent : skin.ink,
            ),
          ),
        ],
      ),
    ),
  );
}

SliderThemeData _sliderTheme(BuildContext context, StudioSkin skin) {
  final base = SliderTheme.of(context);
  return base.copyWith(
    trackHeight: 3,
    activeTrackColor: skin.accent,
    inactiveTrackColor: skin.well,
    thumbColor: skin.accent,
    overlayColor: skin.accent.withValues(alpha: .14),
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
    overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
  );
}
