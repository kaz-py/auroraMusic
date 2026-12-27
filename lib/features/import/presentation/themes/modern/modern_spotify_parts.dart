/// Small pieces of the Modern import board. Owner: Modern theme.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// Below this window width the board's small controls grow to touch size.
const _phoneWidth = 600.0;
const _touchSize = 40.0;

/// Height of a board control: [desktop] there, a full touch target on phones.
double modernSpotifyControlHeight(BuildContext context, double desktop) =>
    MediaQuery.sizeOf(context).width < _phoneWidth
    ? math.max(desktop, _touchSize)
    : desktop;

/// The board's small outlined chip button.
class ModernSpotifyChip extends StatelessWidget {
  const ModernSpotifyChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.height = 36,
    this.fontSize = 14,
    this.padding = 16,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height, fontSize, padding;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onPressed,
        child: Container(
          height: modernSpotifyControlHeight(context, height),
          padding: EdgeInsets.symmetric(horizontal: padding),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.border),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: Cristal.ui(
                fontSize,
                color: onPressed == null ? c.text3 : c.text2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined status badge; [color] tints the border and the content.
class ModernSpotifyBadge extends StatelessWidget {
  const ModernSpotifyBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;

  /// A status dot is drawn when there is no icon.
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 26),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon ?? Icons.circle, size: icon == null ? 6 : 13, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(12, color: color, height: 1.2),
          ),
        ),
      ],
    ),
  );
}

/// Dashed rounded outline of the file drop area.
class ModernDashedBorder extends CustomPainter {
  ModernDashedBorder(this.color);

  final Color color;

  static const _dash = 5.0, _space = 4.0, _width = 1.5, _radius = 18.0;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(_width / 2),
          const Radius.circular(_radius),
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..color = color;
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += _dash + _space) {
        canvas.drawPath(metric.extractPath(at, at + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(ModernDashedBorder old) => old.color != color;
}
