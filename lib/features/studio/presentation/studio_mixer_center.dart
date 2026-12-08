import 'package:flutter/material.dart';

import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_skin.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';

/// Crossfader, curve, master, meters and the recording transport.
class StudioMixerCenter extends StatelessWidget {
  const StudioMixerCenter({
    super.key,
    required this.controller,
    required this.skin,
  });

  final StudioController controller;
  final StudioSkin skin;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('studio-mixer-center'),
    padding: const EdgeInsets.all(14),
    decoration: skin.panelDecoration(),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('MEZCLA', style: skin.label(10, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('A', style: skin.mono(12, color: skin.accent)),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: skin.accent,
                  inactiveTrackColor: skin.well,
                  thumbColor: skin.accent,
                  overlayColor: skin.accent.withValues(alpha: .14),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                ),
                child: Slider(
                  value: controller.crossfader.clamp(-1.0, 1.0),
                  min: -1,
                  max: 1,
                  divisions: 40,
                  onChanged: controller.setCrossfader,
                  semanticFormatterCallback: (value) =>
                      'Crossfader ${(value * 100).round()}',
                ),
              ),
            ),
            Text('B', style: skin.mono(12, color: skin.accent)),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final curve in MixerCrossfadeCurve.values)
              _CurveChip(
                label: _curveLabel(curve),
                selected: controller.curve == curve,
                skin: skin,
                onTap: () => controller.setCurve(curve),
              ),
          ],
        ),
        Divider(height: 20, color: skin.border),
        Text('MASTER', style: skin.label(10, weight: FontWeight.w800)),
        Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  activeTrackColor: skin.accent,
                  inactiveTrackColor: skin.well,
                  thumbColor: skin.accent,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5,
                  ),
                ),
                child: Slider(
                  value: controller.masterGainDb.clamp(
                    StudioController.minGainDb,
                    StudioController.maxGainDb,
                  ),
                  min: StudioController.minGainDb,
                  max: StudioController.maxGainDb,
                  divisions: 48,
                  onChanged: controller.setMasterGain,
                  semanticFormatterCallback: (value) =>
                      'Master ${value.toStringAsFixed(1)} decibelios',
                ),
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                '${controller.masterGainDb > 0 ? '+' : ''}'
                '${controller.masterGainDb.toStringAsFixed(1)} dB',
                textAlign: TextAlign.right,
                style: skin.mono(10),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: _Meter(label: 'L', value: controller.peakLeft, skin: skin),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Meter(
                label: 'R',
                value: controller.peakRight,
                skin: skin,
              ),
            ),
          ],
        ),
        Divider(height: 20, color: skin.border),
        Row(
          children: [
            _RecordButton(
              recording: controller.isRecording,
              skin: skin,
              onTap: controller.toggleRecording,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    controller.isRecording
                        ? studioTime(
                            Duration(seconds: controller.recordingSecs.round()),
                          )
                        : 'REC',
                    style: skin.mono(
                      16,
                      color: controller.isRecording ? skin.live : skin.muted,
                    ),
                  ),
                  Text(
                    controller.isRecording ? 'Grabando master' : 'Sin grabar',
                    style: skin.label(10),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          controller.recordingPath == null
              ? 'Se guarda en ${controller.outputDirectoryPath}'
              : 'Archivo: ${controller.recordingPath}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: skin.label(9, color: skin.muted),
        ),
      ],
    ),
  );
}

class _CurveChip extends StatelessWidget {
  const _CurveChip({
    required this.label,
    required this.selected,
    required this.skin,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final StudioSkin skin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: skin.radius,
    child: Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? skin.accent : null,
        border: Border.all(color: selected ? skin.accent : skin.border),
        borderRadius: skin.radius,
      ),
      child: Text(
        label,
        style: skin.label(
          9,
          weight: FontWeight.w800,
          color: selected ? skin.onAccent : skin.muted,
        ),
      ),
    ),
  );
}

class _Meter extends StatelessWidget {
  const _Meter({required this.label, required this.value, required this.skin});
  final String label;
  final double value;
  final StudioSkin skin;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(label, style: skin.mono(9, color: skin.muted)),
      const SizedBox(width: 5),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            minHeight: 5,
            value: value.isFinite ? value.clamp(0.0, 1.0) : 0.0,
            color: value > .92 ? skin.live : skin.accent,
            backgroundColor: skin.well,
          ),
        ),
      ),
    ],
  );
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({
    required this.recording,
    required this.skin,
    required this.onTap,
  });
  final bool recording;
  final StudioSkin skin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: const ValueKey('studio-record'),
    onTap: onTap,
    borderRadius: skin.radius,
    child: Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: recording ? skin.live : null,
        border: Border.all(color: recording ? skin.live : skin.border),
        shape: BoxShape.circle,
      ),
      child: Icon(
        recording ? Icons.stop_rounded : Icons.fiber_manual_record,
        size: 22,
        color: recording ? skin.onAccent : skin.live,
      ),
    ),
  );
}

String _curveLabel(MixerCrossfadeCurve curve) => switch (curve) {
  MixerCrossfadeCurve.linear => 'LINEAL',
  MixerCrossfadeCurve.constantPower => 'POTENCIA',
  MixerCrossfadeCurve.cut => 'CORTE',
};
