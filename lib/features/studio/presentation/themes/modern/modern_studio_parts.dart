/// Small pieces shared by the Modern Studio panels. Owner: Modern theme.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// `m:ss`, or `hh:mm:ss` when [hours] is set.
String modernStudioTime(num seconds, {bool hours = false}) {
  final total = seconds.isFinite ? math.max(0, seconds.round()) : 0;
  String two(int n) => n.toString().padLeft(2, '0');
  final s = two(total % 60);
  if (hours) return '${two(total ~/ 3600)}:${two(total ~/ 60 % 60)}:$s';
  return '${total ~/ 60}:$s';
}

/// Signed decibels with one decimal.
String modernStudioSigned(double value) =>
    '${value > 0 ? '+' : ''}${value.toStringAsFixed(1)}';

/// Outlined panel of the board.
class ModernStudioCard extends StatelessWidget {
  const ModernStudioCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Cristal.of(context).border),
    ),
    child: child,
  );
}

class ModernStudioBadge extends StatelessWidget {
  const ModernStudioBadge({
    super.key,
    required this.label,
    required this.color,
    this.dot = true,
    this.textColor,
  });

  final String label;
  final Color color;
  final Color? textColor;
  final bool dot;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot) ...[
          Icon(Icons.circle, size: 6, color: color),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: Cristal.ui(
            12,
            weight: 600,
            color: textColor ?? color,
            height: 1.2,
          ),
        ),
      ],
    ),
  );
}

/// Outlined square button; [on] paints border and text with [color].
class ModernStudioButton extends StatelessWidget {
  const ModernStudioButton({
    super.key,
    required this.label,
    required this.onTap,
    this.tooltip,
    this.icon,
    this.color,
    this.on = false,
    this.height = 42,
    this.minWidth = 56,
    this.round = false,
  });

  final String label;
  final String? tooltip;
  final IconData? icon;
  final VoidCallback onTap;
  final Color? color;
  final bool on, round;
  final double height, minWidth;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final tint = color ?? c.accent;
    final foreground = on ? tint : c.text;
    final radius = BorderRadius.circular(round ? height / 2 : 10);
    return Tooltip(
      message: tooltip ?? '',
      child: Semantics(
        button: true,
        label: tooltip ?? label,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Container(
            height: height,
            constraints: BoxConstraints(minWidth: minWidth),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: on ? tint : c.border),
            ),
            child: Center(
              widthFactor: 1,
              child: icon != null
                  ? Icon(icon, size: 20, color: foreground)
                  : Text(
                      label,
                      style: Cristal.ui(
                        13,
                        weight: 700,
                        color: foreground,
                        height: 1,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin accent slider of the mixer.
class ModernStudioSlider extends StatelessWidget {
  const ModernStudioSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.semantics,
    this.divisions,
  });

  final double value, min, max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return SizedBox(
      height: 28,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 4,
          activeTrackColor: c.accent,
          inactiveTrackColor: c.border,
          thumbColor: c.text,
          overlayColor: c.accent.withValues(alpha: .14),
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          tickMarkShape: SliderTickMarkShape.noTickMark,
        ),
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
          semanticFormatterCallback: (_) => semantics,
        ),
      ),
    );
  }
}

/// Four bars showing the output peak of a deck.
class ModernStudioMeter extends StatelessWidget {
  const ModernStudioMeter({super.key, required this.peak});

  final double peak;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final level = peak.isFinite ? peak.clamp(0.0, 1.0) : 0.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 3,
            height: 8.0 + i * 4 - (i == 3 ? 6 : 0),
            margin: const EdgeInsets.only(left: 2),
            color: level > i / 4 ? c.signal : c.border,
          ),
      ],
    );
  }
}

/// Bar waveform with cue marker and playhead; tapping or dragging seeks.
class ModernStudioWaveform extends StatelessWidget {
  const ModernStudioWaveform({
    super.key,
    required this.points,
    required this.positionSecs,
    required this.durationSecs,
    required this.cueSecs,
    required this.onSeek,
  });

  final List<MixerWaveformPoint> points;
  final double positionSecs, durationSecs, cueSecs;
  final ValueChanged<Duration> onSeek;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    void seek(Offset local) {
      final width = context.size?.width ?? 0;
      if (width <= 0 || durationSecs <= 0) return;
      final fraction = (local.dx / width).clamp(0.0, 1.0);
      onSeek(Duration(milliseconds: (fraction * durationSecs * 1000).round()));
    }

    return Semantics(
      label: 'Forma de onda',
      value:
          '${modernStudioTime(positionSecs)} de '
          '${modernStudioTime(durationSecs)}',
      child: Builder(
        builder: (context) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => seek(d.localPosition),
          onHorizontalDragUpdate: (d) => seek(d.localPosition),
          child: SizedBox(
            height: 52,
            width: double.infinity,
            child: CustomPaint(
              painter: _WavePainter(
                points: points,
                position: durationSecs <= 0 ? 0 : positionSecs / durationSecs,
                cue: durationSecs <= 0 || points.isEmpty
                    ? null
                    : cueSecs / durationSecs,
                played: c.accent,
                rest: c.text3.withValues(alpha: .35),
                head: c.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.points,
    required this.position,
    required this.cue,
    required this.played,
    required this.rest,
    required this.head,
  });

  final List<MixerWaveformPoint> points;
  final double position;
  final double? cue;
  final Color played, rest, head;

  static const _step = 6.4, _bar = 4.4;

  @override
  void paint(Canvas canvas, Size size) {
    final bars = size.width ~/ _step;
    final paint = Paint();
    for (var i = 0; i < bars; i++) {
      final raw = points.isEmpty ? 0.0 : points[i * points.length ~/ bars].peak;
      final peak = raw.isFinite ? raw.clamp(0.0, 1.0) : 0.0;
      final height = math.max(2.0, peak * (size.height - 8));
      paint.color = i / bars < position ? played : rest;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * _step, (size.height - height) / 2, _bar, height),
          const Radius.circular(1.5),
        ),
        paint,
      );
    }
    if (points.isEmpty) return;
    final at = cue;
    if (at != null) {
      final x = at.clamp(0.0, 1.0) * size.width;
      paint.color = played;
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), paint);
      canvas.drawPath(
        Path()
          ..moveTo(x - 3, 0)
          ..lineTo(x + 4, 0)
          ..lineTo(x + .5, 6)
          ..close(),
        paint,
      );
    }
    paint.color = head;
    canvas.drawRect(
      Rect.fromLTWH(position.clamp(0.0, 1.0) * size.width, 0, 2, size.height),
      paint,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.position != position ||
      old.cue != cue ||
      old.points != points ||
      old.played != played ||
      old.rest != rest;
}
