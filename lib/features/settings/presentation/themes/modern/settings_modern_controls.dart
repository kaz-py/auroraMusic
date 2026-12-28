import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';

/// Board measures of the Modern settings controls.
const _pillHeight = 36.0;
const _pillRadius = 18.0;
const _pillPadding = 16.0;

/// Heading of a settings block: title, then an optional description.
class ModernSettingsHeading extends StatelessWidget {
  const ModernSettingsHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.titleSize = 18,
  });

  final String title;
  final String? subtitle;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: Cristal.ui(
              titleSize,
              weight: 800,
              color: c.text,
              height: 1.2,
            ),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: Cristal.ui(14, weight: 500, color: c.text2, height: 1.35),
          ),
        ],
      ],
    );
  }
}

/// Outlined pill of the Modern settings: thin border, accent when selected.
class ModernPillChip extends StatelessWidget {
  const ModernPillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final color = selected ? c.accent : c.text2;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(_pillRadius),
        onTap: onTap,
        child: Container(
          height: _pillHeight,
          padding: const EdgeInsets.symmetric(horizontal: _pillPadding),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_pillRadius),
            border: Border.all(color: selected ? c.accent : c.border),
          ),
          child: Text(label, style: Cristal.ui(14, weight: 600, color: color)),
        ),
      ),
    );
  }
}

/// Miniature of a theme for its choice card, drawn with the theme's colours.
class ModernThemeThumb extends StatelessWidget {
  const ModernThemeThumb({super.key, required this.kind});

  /// Theme key: atelier, modern, brasa or slush.
  final String kind;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: _thumbHeight,
    child: CustomPaint(painter: _ThemeThumbPainter(kind, Cristal.of(context))),
  );
}

const _thumbHeight = 110.0;

/// Board colours of the thumbnails that are not Modern's own palette.
const _atelierPaper = Color(0xfff4eee3);
const _atelierInk = Color(0xff1e1a16);
const _atelierAccent = Color(0xffb4532a);
const _slushScreen = Color(0xffe9e0ff);
const _modernAuraDark = Color(0x3dd08a4e);
const _modernAuraLight = Color(0x3de39a5a);
const _auraRadiusX = 90.0;
const _auraRadiusY = 70.0;

class _ThemeThumbPainter extends CustomPainter {
  _ThemeThumbPainter(this.kind, this.c);

  final String kind;
  final Cristal c;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(12),
    );
    switch (kind) {
      case 'atelier':
        _atelier(canvas, size, rrect);
      case 'brasa':
        _brasa(canvas, size, rrect);
      case 'slush':
        _slush(canvas, size, rrect);
      default:
        _modern(canvas, size, rrect);
    }
  }

  void _atelier(Canvas canvas, Size s, RRect frame) {
    canvas.drawRRect(frame, Paint()..color = _atelierPaper);
    final ink = Paint()..color = _atelierInk;
    canvas.drawRect(Rect.fromLTWH(14, 16, s.width * .6, 10), ink);
    canvas.drawRect(
      Rect.fromLTWH(14, 34, s.width * .4, 6),
      Paint()..color = _atelierInk.withValues(alpha: .4),
    );
    canvas.drawRect(Rect.fromLTWH(14, s.height - 20, s.width - 28, 1), ink);
    final diamond = Offset(s.width * .4 + 4.5, s.height - 16 - 4.5);
    canvas.save();
    canvas.translate(diamond.dx, diamond.dy);
    canvas.rotate(.7853981633974483);
    canvas.drawRect(
      const Rect.fromLTWH(-4.5, -4.5, 9, 9),
      Paint()..color = _atelierAccent,
    );
    canvas.restore();
  }

  void _modern(Canvas canvas, Size s, RRect frame) {
    canvas.drawRRect(frame, Paint()..color = c.canvas);
    _aura(canvas, s, frame);
    final border = Paint()
      ..color = c.border
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(frame.deflate(.5), border);
    canvas.drawLine(const Offset(14, 0), Offset(14, s.height), border);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(30, s.height - 32, s.width - 60, 20),
        const Radius.circular(10),
      ),
      border,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(44, s.height - 25, s.width * .4, 6),
        const Radius.circular(3),
      ),
      Paint()..color = c.accent,
    );
  }

  /// Soft elliptic glow at 30 % of the miniature, as on the board.
  void _aura(Canvas canvas, Size s, RRect frame) {
    final color = c.dark ? _modernAuraDark : _modernAuraLight;
    canvas.save();
    canvas.clipRRect(frame);
    canvas.translate(s.width * .3, s.height * .3);
    canvas.scale(1, _auraRadiusY / _auraRadiusX);
    final bounds = Rect.fromCircle(center: Offset.zero, radius: _auraRadiusX);
    canvas.drawCircle(
      Offset.zero,
      _auraRadiusX,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
          stops: const [0, .75],
        ).createShader(bounds),
    );
    canvas.restore();
  }

  void _brasa(Canvas canvas, Size s, RRect frame) {
    canvas.drawRRect(frame, Paint()..color = Brasa.obsidian);
    canvas.drawRect(
      Rect.fromLTWH(14, 16, s.width * .5, 10),
      Paint()..color = Brasa.cream,
    );
    canvas.drawRect(
      Rect.fromLTWH(14, s.height - 22, s.width - 28, 2),
      Paint()..color = Brasa.cream.withValues(alpha: .2),
    );
    final ember = RRect.fromRectAndRadius(
      Rect.fromLTWH(14, s.height - 23, s.width * .55, 4),
      const Radius.circular(2),
    );
    canvas.drawRRect(
      ember,
      Paint()
        ..color = Brasa.ember.withValues(alpha: .6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawRRect(ember, Paint()..color = Brasa.ember);
  }

  void _slush(Canvas canvas, Size s, RRect frame) {
    canvas.drawRRect(frame, Paint()..color = _slushScreen);
    final outline = Paint()
      ..color = Slush.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final square = RRect.fromRectAndRadius(
      const Rect.fromLTWH(14, 14, 46, 46),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      square.shift(const Offset(3, 3)),
      Paint()..color = Slush.ink,
    );
    canvas.drawRRect(square, Paint()..color = Slush.violet);
    canvas.drawRRect(square, outline);
    canvas.drawCircle(const Offset(87, 37), 15, Paint()..color = Slush.lime);
    canvas.drawCircle(const Offset(87, 37), 15, outline);
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(14, s.height - 30, s.width - 28, 16),
      const Radius.circular(8),
    );
    canvas.drawRRect(pill, Paint()..color = Slush.lime);
    canvas.drawRRect(pill, outline);
  }

  @override
  bool shouldRepaint(_ThemeThumbPainter old) => old.kind != kind || old.c != c;
}
