import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/playback/domain/eq_model.dart';
import 'package:aurora_music/features/playback/application/equalizer_controller.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/features/studio/presentation/themes/slush/slush_eq_band.dart';
import 'package:aurora_music/features/studio/presentation/themes/slush/slush_eq_queue_style.dart';

/// Slush equalizer board: giant «EQ», presets and eight pill sliders.
class SlushEqBoard extends StatefulWidget {
  const SlushEqBoard({
    super.key,
    required this.eq,
    required this.selected,
    required this.onSelect,
    required this.onEngage,
    required this.onSave,
    required this.onImport,
    required this.onExport,
    this.message,
  });
  final EqualizerController eq;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onEngage, onSave, onImport, onExport;
  final String? message;
  @override
  State<SlushEqBoard> createState() => _SlushEqBoardState();
}

class _SlushEqBoardState extends State<SlushEqBoard> {
  bool _fine = false;

  Widget _toggle(String t, bool v, ValueChanged<bool>? f) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Switch(
        value: v,
        onChanged: f,
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Slush.mint : Slush.lilac,
        ),
      ),
      Flexible(
        child: Text(
          t,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final eq = widget.eq;
    final ok = eq.supported;
    final sel = widget.selected.clamp(0, eq.bands.length - 1);
    final note = !ok ? 'Este dispositivo no ofrece EQ' : null;
    final band = eq.bands[sel];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 16,
          children: [
            Text(
              'EQ',
              style: slushHeadline(120, height: .95, color: context.slush.ink),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '8 bandas DSP · preamp automático',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                if (note != null) ...[
                  const SizedBox(height: 6),
                  DecoratedBox(
                    decoration: slushCardDecoration(
                      context,
                      null,
                      SlushRadius.r16,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircleAvatar(
                            radius: 4,
                            backgroundColor: Slush.orange,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              note,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in eq.presets)
              GestureDetector(
                onLongPress: p.builtIn ? null : () => eq.deletePreset(p.name),
                child: _chip(
                  p.name.toUpperCase(),
                  eq.presetName == p.name,
                  ok
                      ? () {
                          eq.applyPreset(p);
                          widget.onEngage();
                        }
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              // 36 on top: the floating disc (32 px below) does not cover the
              // eighth band's dB readout.
              padding: const EdgeInsets.fromLTRB(12, 36, 12, 10),
              decoration: slushCardDecoration(context),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < eq.bands.length; i++)
                    Expanded(
                      child: SlushEqBand(
                        band: eq.bands[i],
                        color: slushBandColors[i % slushBandColors.length],
                        selected: i == sel,
                        enabled: ok,
                        onSelect: () => widget.onSelect(i),
                        onChanged: (db) {
                          widget.onEngage();
                          eq.setGain(i, db);
                        },
                        onReset: () => eq.resetBand(i),
                      ),
                    ),
                ],
              ),
            ),
            const Positioned(right: -10, top: -52, child: SlushEqDisc()),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            _toggle(
              'A/B sin EQ',
              eq.bypass,
              ok && eq.enabled ? eq.setBypass : null,
            ),
            _toggle(
              'Preamp automático',
              eq.autoPreamp,
              ok ? eq.setAutoPreamp : null,
            ),
            _toggle('EQ activo', eq.enabled, ok ? eq.setEnabled : null),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: context.slush.ink,
                foregroundColor: context.slush.paper,
              ),
              onPressed: ok ? widget.onSave : null,
              icon: const Icon(Icons.check, size: 16),
              label: const Text('GUARDAR'),
            ),
            OutlinedButton(
              onPressed: widget.onImport,
              child: const Text('IMPORTAR'),
            ),
            OutlinedButton(
              onPressed: widget.onExport,
              child: const Text('EXPORTAR'),
            ),
            OutlinedButton(
              onPressed: () => setState(() => _fine = !_fine),
              child: Text(_fine ? 'OCULTAR AJUSTE' : 'AJUSTE FINO'),
            ),
          ],
        ),
        if (widget.message != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                widget.message!,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        if (_fine) ...[
          const SizedBox(height: 8),
          Text(
            'Banda ${sel + 1} · ${eqFrequencyLabel(band.frequency)} · '
            '${slushGainLabel(band.gainDb)} · Q ${band.q.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          _fineSlider(
            'Frecuencia',
            math.log(band.frequency / eqMinHz) / math.log(eqMaxHz / eqMinHz),
            ok
                ? (t) {
                    widget.onEngage();
                    eq.setBand(
                      sel,
                      band.copyWith(
                        frequency: eqMinHz * math.pow(eqMaxHz / eqMinHz, t),
                      ),
                    );
                  }
                : null,
          ),
          _fineSlider(
            'Q (ancho)',
            math.log(band.q / eqMinQ) / math.log(eqMaxQ / eqMinQ),
            ok
                ? (t) {
                    widget.onEngage();
                    eq.setBand(
                      sel,
                      band.copyWith(q: eqMinQ * math.pow(eqMaxQ / eqMinQ, t)),
                    );
                  }
                : null,
          ),
          TextButton(
            onPressed: ok ? () => eq.resetBand(sel) : null,
            child: const Text('REINICIAR BANDA'),
          ),
        ],
      ],
    );
  }

  Widget _fineSlider(String l, double v, ValueChanged<double>? f) => Row(
    children: [
      Flexible(
        flex: 2,
        child: Text(l, maxLines: 2, style: const TextStyle(fontSize: 12)),
      ),
      Expanded(
        flex: 5,
        child: Slider(
          value: v.clamp(0.0, 1.0),
          onChanged: f,
          semanticFormatterCallback: (_) => l,
        ),
      ),
    ],
  );

  Widget _chip(String t, bool on, VoidCallback? f) => slushPillButton(
    context,
    onTap: f,
    fill: on ? context.slush.ink : context.slush.paper,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    child: Text(
      t,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: on ? context.slush.paper : context.slush.ink,
      ),
    ),
  );
}
