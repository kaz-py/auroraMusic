import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/playback/domain/eq_model.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/features/studio/presentation/themes/slush/slush_eq_queue_style.dart';

class SlushEqDisc extends StatelessWidget {
  const SlushEqDisc({super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Slush.ink,
        border: Border.fromBorderSide(
          BorderSide(color: context.slush.line, width: SlushStroke.strong),
        ),
        boxShadow: const [BoxShadow(color: Slush.ink, spreadRadius: 2)],
      ),
      child: Center(
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Slush.mint,
            border: Border.fromBorderSide(context.slush.border),
          ),
          child: const Center(
            child: CircleAvatar(radius: 3, backgroundColor: Slush.ink),
          ),
        ),
      ),
    ),
  );
}

/// Vertical pill slider: filled from 0 dB with a «−» knob.
class SlushEqBand extends StatelessWidget {
  const SlushEqBand({
    super.key,
    required this.band,
    required this.color,
    required this.selected,
    required this.enabled,
    required this.onSelect,
    required this.onChanged,
    required this.onReset,
  });
  final EqBand band;
  final Color color;
  final bool selected, enabled;
  final VoidCallback onSelect, onReset;
  final ValueChanged<double> onChanged;

  static const _h = 170.0, _w = 34.0, _k = 28.0;

  double _dbAt(double dy) {
    final t = ((dy - _k / 2) / (_h - _k)).clamp(0.0, 1.0);
    return ((eqMaxDb - t * (eqMaxDb - eqMinDb)) * 10).round() / 10;
  }

  @override
  Widget build(BuildContext context) {
    final t = (eqMaxDb - band.gainDb) / (eqMaxDb - eqMinDb);
    final knobY = _k / 2 + t * (_h - _k);
    final zeroY = _k / 2 + (eqMaxDb / (eqMaxDb - eqMinDb)) * (_h - _k);
    final top = math.min(knobY, zeroY), bottom = math.max(knobY, zeroY);
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            slushGainLabel(band.gainDb),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label:
              '${eqFrequencyLabel(band.frequency)} ${band.gainDb.toStringAsFixed(1)} decibelios',
          slider: true,
          onIncrease: enabled
              ? () => onChanged((band.gainDb + .5).clamp(eqMinDb, eqMaxDb))
              : null,
          onDecrease: enabled
              ? () => onChanged((band.gainDb - .5).clamp(eqMinDb, eqMaxDb))
              : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: enabled ? onReset : null,
            onTapDown: enabled
                ? (d) {
                    onSelect();
                    onChanged(_dbAt(d.localPosition.dy));
                  }
                : null,
            onVerticalDragStart: enabled ? (_) => onSelect() : null,
            onVerticalDragUpdate: enabled
                ? (d) => onChanged(_dbAt(d.localPosition.dy))
                : null,
            child: SizedBox(
              width: _w + 8,
              height: _h,
              child: Center(
                child: SizedBox(
                  width: _w,
                  height: _h,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: context.slush.inset,
                          borderRadius: BorderRadius.circular(_w / 2),
                          border: Border.all(
                            color: context.slush.line,
                            width: selected
                                ? SlushStroke.strong
                                : SlushStroke.base,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 2,
                        right: 2,
                        top: top,
                        height: bottom - top,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            border: Border.symmetric(
                              horizontal: BorderSide(
                                color: context.slush.line,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: (_w - _k) / 2,
                        top: knobY - _k / 2,
                        child: Container(
                          width: _k,
                          height: _k,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: context.slush.violetAccent,
                            border: Border.fromBorderSide(context.slush.border),
                          ),
                          child: Center(
                            child: SizedBox(
                              width: 9,
                              height: 2,
                              child: ColoredBox(
                                color: slushOnColor(
                                  context,
                                  context.slush.violetAccent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: onSelect,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: SlushControl.touch),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  eqFrequencyLabel(band.frequency, short: true).toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
