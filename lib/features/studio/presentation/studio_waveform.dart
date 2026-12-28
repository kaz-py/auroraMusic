import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_skin.dart';

/// Waveform overview of a deck with the playhead and the stored cue point.
class StudioWaveform extends StatelessWidget {
  const StudioWaveform({
    super.key,
    required this.points,
    required this.positionSecs,
    required this.durationSecs,
    required this.cueSecs,
    required this.skin,
    this.onSeek,
  });

  final List<MixerWaveformPoint> points;
  final double positionSecs;
  final double durationSecs;
  final double cueSecs;
  final StudioSkin skin;
  final ValueChanged<Duration>? onSeek;

  @override
  Widget build(BuildContext context) {
    final duration = durationSecs > 0 ? durationSecs : 1.0;
    final progress = (positionSecs / duration).clamp(0.0, 1.0);
    final cue = (cueSecs / duration).clamp(0.0, 1.0);
    return Semantics(
      label: 'Forma de onda del deck',
      value: '${(progress * 100).round()} %',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: onSeek == null
            ? null
            : (details) {
                final box = context.findRenderObject() as RenderBox?;
                if (box == null) return;
                final fraction = (details.localPosition.dx / box.size.width)
                    .clamp(0.0, 1.0);
                onSeek!(
                  Duration(milliseconds: (duration * fraction * 1000).round()),
                );
              },
        child: SizedBox(
          height: 74,
          width: double.infinity,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _WaveformPainter(
                points: points,
                progress: progress,
                cue: cue,
                skin: skin,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.points,
    required this.progress,
    required this.cue,
    required this.skin,
  });

  final List<MixerWaveformPoint> points;
  final double progress;
  final double cue;
  final StudioSkin skin;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, skin.radius.topLeft),
      Paint()..color = skin.well.withValues(alpha: .55),
    );
    final center = size.height / 2;
    canvas.drawLine(
      Offset(0, center),
      Offset(size.width, center),
      Paint()
        ..color = skin.border.withValues(alpha: .7)
        ..strokeWidth = 1,
    );
    if (points.isNotEmpty) {
      final barWidth = math.max(1.0, size.width / points.length * .62);
      final step = size.width / points.length;
      for (var i = 0; i < points.length; i++) {
        final point = points[i];
        final peak = point.peak.isFinite ? point.peak.clamp(0.0, 1.0) : 0.0;
        final rms = point.rms.isFinite ? point.rms.clamp(0.0, 1.0) : 0.0;
        final x = i * step + (step - barWidth) / 2;
        final played = (i / points.length) <= progress;
        final color = played
            ? skin.accent.withValues(alpha: .9)
            : skin.muted.withValues(alpha: .45);
        final half = math.max(1.0, peak * (size.height / 2 - 3));
        canvas.drawRect(
          Rect.fromLTRB(x, center - half, x + barWidth, center + half),
          Paint()..color = color,
        );
        if (rms > 0) {
          final rmsHalf = math.max(1.0, rms * (size.height / 2 - 6));
          canvas.drawRect(
            Rect.fromLTRB(x, center - rmsHalf, x + barWidth, center + rmsHalf),
            Paint()..color = skin.accent,
          );
        }
      }
    }
    final playX = progress * size.width;
    canvas.drawLine(
      Offset(playX, 0),
      Offset(playX, size.height),
      Paint()
        ..color = skin.ink
        ..strokeWidth = 2,
    );
    final cueX = cue * size.width;
    final cuePath = Path()
      ..moveTo(cueX, 0)
      ..lineTo(cueX + 8, 0)
      ..lineTo(cueX, 8)
      ..close();
    canvas.drawPath(cuePath, Paint()..color = skin.live);
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.points != points ||
      old.progress != progress ||
      old.cue != cue ||
      old.skin != skin;
}
