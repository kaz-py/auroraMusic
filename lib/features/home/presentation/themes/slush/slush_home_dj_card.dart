import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/home/presentation/themes/slush/slush_home_widgets.dart';

/// Yellow «DJ personal» card. [compact] (mobile): title and Play button in one
/// row, no wave. Reuses [AppController.startDjSession] and
/// [AppController.refreshRecommendations].
class SlushDjCard extends StatelessWidget {
  const SlushDjCard({
    super.key,
    required this.controller,
    required this.count,
    this.compact = false,
  });
  final AppController controller;
  final int count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = context.slush;
    final detail = count == 0
        ? 'Tus favoritas y escuchas recientes, mezcladas por el DJ'
        : '$count pistas · tus favoritas y escuchas recientes';
    final play = SlushHomeCircle(
      size: compact ? 64 : 52,
      fill: Slush.ink,
      fg: Slush.lime,
      icon: Icons.play_arrow_rounded,
      label: 'Iniciar DJ personal',
      onTap: () => c.startDjSession(),
    );
    final title = Text(
      'Mix de medianoche',
      style: slushHeadline(compact ? 26 : 32, height: 1.05, color: Slush.ink),
    );
    final body = Text(
      detail,
      maxLines: compact ? 2 : 3,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14,
        height: 1.35,
        fontWeight: FontWeight.w500,
        color: Slush.ink,
      ),
    );
    return DecoratedBox(
      decoration: slushHomeCardDecoration(context, Slush.yellow),
      child: Padding(
        padding: EdgeInsets.all(compact ? 20 : 24),
        child: compact
            ? Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SlushHomeTag('DJ personal'),
                        const SizedBox(height: 10),
                        title,
                        const SizedBox(height: 4),
                        body,
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  play,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SlushHomeTag('DJ personal'),
                  const SizedBox(height: 14),
                  title,
                  const SizedBox(height: 8),
                  body,
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 44,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _WavePainter(Slush.ink, p.ink2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      play,
                      SlushHomePill(
                        'Otro mix',
                        c.refreshRecommendations,
                        icon: Icons.auto_awesome,
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

/// Rounded-bar wave: the first 45 % in ink, the rest dimmed. Decorative and
/// static.
class _WavePainter extends CustomPainter {
  const _WavePainter(this.on, this.off);
  final Color on, off;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 7.0;
    final n = (size.width / step).floor();
    final paint = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final v =
          (math.sin(i * .55) + math.sin(i * 1.7 + 1) * .6 + math.cos(i * .23))
              .abs() /
          2.2;
      final h = (size.height * (.18 + v * .82)).clamp(4.0, size.height);
      final x = i * step + 1.5;
      paint.color = i < n * .45 ? on : off.withValues(alpha: .45);
      canvas.drawLine(
        Offset(x, (size.height - h) / 2),
        Offset(x, (size.height + h) / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.on != on || old.off != off;
}
