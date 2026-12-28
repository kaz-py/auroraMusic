import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_style.dart';

/// Record label: accent background, lilac circle and white/yellow semicircles
/// clipped by the edge.
class SlushLabelArt extends StatelessWidget {
  const SlushLabelArt({super.key, required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _LabelPainter(color), size: Size.infinite);
}

class _LabelPainter extends CustomPainter {
  const _LabelPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, r * .035)
      ..color = Slush.ink;
    Paint fill(Color f) => Paint()..color = f;
    final lilac = c + Offset(r * .38, -r * .42);
    canvas.drawCircle(lilac, r * .27, fill(Slush.lilac));
    canvas.drawCircle(lilac, r * .27, stroke);
    final base = c + Offset(0, r * .2);
    final white = Rect.fromCircle(center: base, radius: r * .62);
    final yellow = Rect.fromCircle(center: base, radius: r * .38);
    canvas.drawArc(white, math.pi, math.pi, true, fill(slushPaperLight));
    canvas.drawArc(white, math.pi, math.pi, true, stroke);
    canvas.drawArc(yellow, math.pi, math.pi, true, fill(Slush.yellow));
    canvas.drawArc(yellow, math.pi, math.pi, true, stroke);
    canvas.drawCircle(c, r * .07, fill(slushPaperLight));
    canvas.drawCircle(c, r * .07, stroke);
  }

  @override
  bool shouldRepaint(_LabelPainter old) => old.color != color;
}
