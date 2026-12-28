import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/playback/application/equalizer_controller.dart';
import 'package:aurora_music/features/playback/domain/eq_model.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_eq_format.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_switch.dart';

/// Width from which the band controls sit in the board's single row.
const _rowWidth = 900.0;
const _headingWidth = 200.0;
const _preampWidth = 240.0;
const _columnGap = 32.0;

/// Fine adjustment of the selected band and the automatic preamp.
class ModernEqBandControls extends StatelessWidget {
  const ModernEqBandControls({
    super.key,
    required this.eq,
    required this.selected,
    required this.onEngage,
  });

  final EqualizerController eq;
  final int selected;
  final VoidCallback onEngage;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final supported = eq.supported;
    final band = eq.bands[selected];
    void set(EqBand next) {
      onEngage();
      eq.setBand(selected, next);
    }

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Banda ${selected + 1}',
            style: Cristal.ui(20, weight: 800, color: c.text),
          ),
        ),
        const SizedBox(height: 8),
        ModernOutlineButton(
          label: 'Reiniciar banda',
          icon: Icons.refresh,
          height: 36,
          radius: 18,
          fontSize: 14,
          padding: 14,
          onPressed: supported ? () => eq.resetBand(selected) : null,
        ),
      ],
    );
    final sliders = [
      _BandSlider(
        label: 'Frecuencia',
        display: modernHzLabel(band.frequency),
        value: math.log(band.frequency / eqMinHz) / math.log(eqMaxHz / eqMinHz),
        onChanged: supported
            ? (t) => set(
                band.copyWith(
                  frequency:
                      eqMinHz * math.pow(eqMaxHz / eqMinHz, t).toDouble(),
                ),
              )
            : null,
      ),
      _BandSlider(
        label: 'Ganancia',
        display: modernDbLabel(band.gainDb),
        value: (band.gainDb - eqMinDb) / (eqMaxDb - eqMinDb),
        onChanged: supported
            ? (t) => set(
                band.copyWith(
                  gainDb:
                      ((eqMinDb + t * (eqMaxDb - eqMinDb)) * 10).round() / 10,
                ),
              )
            : null,
      ),
      _BandSlider(
        label: 'Q (ancho)',
        display: modernQLabel(band.q),
        value: math.log(band.q / eqMinQ) / math.log(eqMaxQ / eqMinQ),
        onChanged: supported
            ? (t) => set(
                band.copyWith(
                  q: eqMinQ * math.pow(eqMaxQ / eqMinQ, t).toDouble(),
                ),
              )
            : null,
      ),
    ];
    final applied = eq.autoPreamp
        ? 20 * math.log(eqAutoPreamp(eq.bands)) / math.ln10
        : 0.0;
    final preamp = Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Preamp automático', style: Cristal.ui(14, color: c.text)),
                const SizedBox(height: 4),
                Text(
                  modernDbLabel(applied),
                  style: Cristal.mono(13, color: c.text2, tracking: 0),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          IgnorePointer(
            ignoring: !supported,
            child: ModernSwitch(
              label: 'Preamp automático',
              value: eq.autoPreamp,
              onChanged: eq.setAutoPreamp,
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= _rowWidth) {
          return Row(
            children: [
              SizedBox(width: _headingWidth, child: heading),
              for (final slider in sliders) ...[
                const SizedBox(width: _columnGap),
                Expanded(child: slider),
              ],
              const SizedBox(width: _columnGap),
              SizedBox(width: _preampWidth, child: preamp),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: heading),
            for (final slider in sliders) ...[
              const SizedBox(height: 16),
              slider,
            ],
            const SizedBox(height: 16),
            preamp,
          ],
        );
      },
    );
  }
}

class _BandSlider extends StatelessWidget {
  const _BandSlider({
    required this.label,
    required this.display,
    required this.value,
    required this.onChanged,
  });

  final String label, display;
  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: Cristal.ui(14, color: c.text)),
            ),
            Text(
              display,
              style: Cristal.mono(14, color: c.accentStrong, tracking: 0),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            activeTrackColor: c.accent,
            inactiveTrackColor: c.glassHover,
            thumbColor: c.accent,
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 8,
              elevation: 0,
              pressedElevation: 0,
            ),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: SizedBox(
            height: 20,
            child: Slider(
              padding: EdgeInsets.zero,
              value: value.clamp(0.0, 1.0),
              onChanged: onChanged,
              semanticFormatterCallback: (_) => '$label $display',
            ),
          ),
        ),
      ],
    );
  }
}
