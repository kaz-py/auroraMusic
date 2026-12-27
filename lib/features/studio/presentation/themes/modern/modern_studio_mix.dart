/// Centre column of the Modern Studio board: crossfader, master, recording and
/// session time. Owner: Modern theme.
library;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';

const _curves = {
  MixerCrossfadeCurve.constantPower: 'Suave',
  MixerCrossfadeCurve.linear: 'Lineal',
  MixerCrossfadeCurve.cut: 'Corte',
};

class ModernStudioMix extends StatelessWidget {
  const ModernStudioMix({
    super.key,
    required this.controller,
    required this.fill,
  });

  final StudioController controller;

  /// Pins the session line to the bottom of a column of fixed height.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final master = controller.masterGainDb;
    final display = '${modernStudioSigned(master)} dB';
    return KeyedSubtree(
      key: const ValueKey('studio-mixer-center'),
      child: ModernStudioCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Mezcla',
                    style: Cristal.ui(18, weight: 800, color: c.text),
                  ),
                ),
                ModernStudioBadge(
                  label: 'Master $display',
                  color: c.accent,
                  dot: false,
                ),
              ],
            ),
            const SizedBox(height: 12),
            ..._crossfader(c),
            const SizedBox(height: 8),
            _curve(c),
            Divider(height: 24, color: c.border),
            Row(
              children: [
                Text('Master', style: Cristal.ui(11, color: c.text2)),
                const SizedBox(width: 8),
                Expanded(
                  child: ModernStudioSlider(
                    value: master,
                    min: StudioController.minGainDb,
                    max: StudioController.maxGainDb,
                    divisions: 48,
                    semantics: 'Master $display',
                    onChanged: controller.setMasterGain,
                  ),
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    display,
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.right,
                    style: Cristal.mono(11, color: c.text, tracking: 0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _level(c),
            Divider(height: 24, color: c.border),
            ..._recording(c),
            if (fill) const Spacer() else const SizedBox(height: 14),
            Divider(height: 16, color: c.border),
            Row(
              children: [
                Expanded(
                  child: Text('Sesión', style: Cristal.ui(11, color: c.text2)),
                ),
                Text(
                  modernStudioTime(
                    controller.sessionElapsed.inSeconds,
                    hours: true,
                  ),
                  style: Cristal.mono(11, color: c.text, tracking: 0),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _crossfader(Cristal c) {
    final value = controller.crossfader;
    final deckA = ((1 - value) * 50).round();
    Widget label(String text, TextAlign align) => Expanded(
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: Cristal.mono(11, color: c.text2, tracking: 0),
      ),
    );
    Text deck(String text) => Text(text, style: Cristal.ui(10, color: c.text3));
    return [
      Row(
        children: [
          label('A · $deckA', TextAlign.left),
          label('Crossfader', TextAlign.center),
          label('B · ${100 - deckA}', TextAlign.right),
        ],
      ),
      ModernStudioSlider(
        value: value,
        min: -1,
        max: 1,
        semantics: 'Crossfader A $deckA, B ${100 - deckA}',
        onChanged: controller.setCrossfader,
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [deck('Deck A'), deck('Deck B')],
      ),
    ];
  }

  Widget _curve(Cristal c) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      Text('Curva', style: Cristal.ui(11, color: c.text2)),
      Wrap(
        spacing: 2,
        children: [
          for (final entry in _curves.entries)
            ModernStudioButton(
              label: entry.value,
              height: 30,
              minWidth: 50,
              on: controller.curve == entry.key,
              onTap: () => controller.setCurve(entry.key),
            ),
        ],
      ),
    ],
  );

  Widget _level(Cristal c) {
    final peak = controller.peakLeft > controller.peakRight
        ? controller.peakLeft
        : controller.peakRight;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: LinearProgressIndicator(
        minHeight: 6,
        value: peak.isFinite ? peak.clamp(0.0, 1.0) : 0,
        color: c.accent,
        backgroundColor: c.border,
        semanticsLabel: 'Nivel de salida',
      ),
    );
  }

  List<Widget> _recording(Cristal c) {
    final on = controller.isRecording;
    final directory = controller.outputDirectoryPath;
    return [
      Row(
        children: [
          Icon(Icons.circle, size: 8, color: on ? c.like : c.text3),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'REC',
              style: Cristal.ui(12, weight: 700, color: on ? c.like : c.text2),
            ),
          ),
          Text(
            modernStudioTime(controller.recordingSecs, hours: true),
            style: Cristal.mono(15, color: c.text, tracking: 0),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Semantics(
        button: true,
        child: InkWell(
          key: const ValueKey('studio-record'),
          borderRadius: BorderRadius.circular(10),
          onTap: controller.toggleRecording,
          child: Container(
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: on ? c.like : c.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  on ? Icons.stop_rounded : Icons.fiber_manual_record_rounded,
                  size: 16,
                  color: c.like,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    on ? 'Detener y guardar' : 'Grabar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(
                      14,
                      weight: 700,
                      color: on ? c.like : c.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Tooltip(
        message: controller.recordingPath ?? directory,
        child: Text(
          'Se guarda en '
          '${p.basename(p.dirname(directory))}/${p.basename(directory)}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: Cristal.ui(11, color: c.text2),
        ),
      ),
    ];
  }
}
