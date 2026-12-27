/// Icons of the Modern boards, drawn from the same 24×24 SVG path data.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

/// One board icon: [stroke] is the outlined path, [fill] the solid one.
@immutable
class ModernGlyphData {
  const ModernGlyphData({this.stroke = '', this.fill = '', this.width = 1.8});

  final String stroke, fill;

  /// Stroke width in view-box units.
  final double width;
}

/// Paths copied from the boards; circles and rectangles are written as arcs.
abstract final class ModernGlyphs {
  static const logo = ModernGlyphData(
    stroke: 'M6 14v-4M10 17V7M14 15V9M18 13v-2',
    width: 2.4,
  );
  static const home = ModernGlyphData(stroke: 'M4 11l8-7 8 7v9h-5v-6H9v6H4z');
  static const search = ModernGlyphData(
    stroke: 'M4 11a7 7 0 1014 0a7 7 0 10-14 0M20 20l-4-4',
  );
  static const library = ModernGlyphData(
    stroke: 'M5 4v16M10 4v16M15 4.5l4.5 15',
  );
  static const dj = ModernGlyphData(
    stroke: 'M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z',
  );
  static const download = ModernGlyphData(
    stroke: 'M12 4v11M7 10l5 5 5-5M5 20h14',
  );
  static const jam = ModernGlyphData(
    stroke:
        'M6 8a3 3 0 106 0a3 3 0 10-6 0M14.5 9a2.5 2.5 0 105 0'
        'a2.5 2.5 0 10-5 0M3 19c0-3 2.7-5 6-5s6 2 6 5'
        'M15.5 14.2c3 0 5.5 1.6 5.5 4.8',
  );
  static const friends = ModernGlyphData(stroke: 'M4 6h16v10H9l-5 4z');
  static const artists = ModernGlyphData(
    stroke: 'M9 6a3 3 0 016 0v5a3 3 0 01-6 0zM5 11a7 7 0 0014 0M12 18v3',
  );

  /// Rail equalizer: sliders with a knob on each.
  static const equalizerKnobs = ModernGlyphData(
    stroke:
        'M6 4v8M6 16v4M12 4v2M12 10v10M18 4v9M18 17v3'
        'M4 14a2 2 0 104 0a2 2 0 10-4 0M10 8a2 2 0 104 0a2 2 0 10-4 0'
        'M16 15a2 2 0 104 0a2 2 0 10-4 0',
  );
  static const vinyl = ModernGlyphData(
    stroke:
        'M3 12a9 9 0 1018 0a9 9 0 10-18 0M9.5 12a2.5 2.5 0 105 0'
        'a2.5 2.5 0 10-5 0',
  );
  static const equalizer = ModernGlyphData(stroke: 'M6 4v16M12 4v16M18 4v16');
  static const settings = ModernGlyphData(
    stroke:
        'M4 7h9M17 7h3M4 17h3M11 17h9M13 7a2 2 0 104 0a2 2 0 10-4 0'
        'M7 17a2 2 0 104 0a2 2 0 10-4 0',
  );
  static const back = ModernGlyphData(stroke: 'M15 6l-6 6 6 6', width: 2);
  static const forward = ModernGlyphData(stroke: 'M9 6l6 6-6 6', width: 2);
  static const commandSearch = ModernGlyphData(
    stroke: 'M4 11a7 7 0 1014 0a7 7 0 10-14 0M20 20l-4-4',
    width: 2,
  );
  static const minimize = ModernGlyphData(stroke: 'M5 12h14', width: 2);
  static const maximize = ModernGlyphData(
    stroke: 'M7 5h10a2 2 0 012 2v10a2 2 0 01-2 2H7a2 2 0 01-2-2V7a2 2 0 012-2z',
    width: 2,
  );
  static const close = ModernGlyphData(
    stroke: 'M6 6l12 12M18 6L6 18',
    width: 2,
  );

  static const _heartPath =
      'M12 20s-7-4.5-7-10a4 4 0 017-2.6A4 4 0 0119 10c0 5.5-7 10-7 10z';
  static const heart = ModernGlyphData(stroke: _heartPath);
  static const heartFilled = ModernGlyphData(fill: _heartPath);
  static const shuffle = ModernGlyphData(
    stroke: 'M3 7h4l10 10h4M3 17h4l3-3M14 10l3-3h4M18 4l3 3-3 3M18 14l3 3-3 3',
  );
  static const previous = ModernGlyphData(fill: 'M18 6v12l-9-6zM6 6h2v12H6z');
  static const next = ModernGlyphData(fill: 'M6 6v12l9-6zM16 6h2v12h-2z');
  static const play = ModernGlyphData(fill: 'M8 5.5v13l10.5-6.5z');
  static const pause = ModernGlyphData(
    fill:
        'M7 5h2a1 1 0 011 1v12a1 1 0 01-1 1H7a1 1 0 01-1-1V6a1 1 0 011-1z'
        'M15 5h2a1 1 0 011 1v12a1 1 0 01-1 1h-2a1 1 0 01-1-1V6a1 1 0 011-1z',
  );
  static const repeat = ModernGlyphData(
    stroke:
        'M4 12V9a3 3 0 013-3h13M17 3l3 3-3 3M20 12v3a3 3 0 01-3 3H4'
        'M7 21l-3-3 3-3',
  );
  static const lyrics = ModernGlyphData(stroke: 'M5 6h14M5 11h14M5 16h8');
  static const queue = ModernGlyphData(
    stroke: 'M4 6h12M4 12h12M4 18h7M16 15l5 3-5 3z',
  );
  static const devices = ModernGlyphData(
    stroke:
        'M5 5h9a2 2 0 012 2v6a2 2 0 01-2 2H5a2 2 0 01-2-2V7a2 2 0 012-2z'
        'M18.5 9h1.5a1 1 0 011 1v8a1 1 0 01-1 1h-1.500a1 1 0 01-1-1v-8'
        'a1 1 0 011-1zM7 19h5',
  );
  static const volume = ModernGlyphData(
    stroke: 'M4 10v4h4l5 4V6L8 10zM16 9a4 4 0 010 6',
  );
  static const volumeOff = ModernGlyphData(
    stroke: 'M4 10v4h4l5 4V6L8 10zM16 9l5 6M21 9l-5 6',
  );
  static const panel = ModernGlyphData(
    stroke:
        'M5 4h14a2 2 0 012 2v12a2 2 0 01-2 2H5a2 2 0 01-2-2V6a2 2 0 012-2z'
        'M15 4v16',
  );
  static const moon = ModernGlyphData(
    stroke: 'M20 14.5A8 8 0 019.5 4a8 8 0 1010.5 10.5z',
  );
}

/// Draws a [ModernGlyphData] at [size], like an [Icon].
class ModernGlyph extends StatelessWidget {
  const ModernGlyph(this.glyph, {super.key, this.size = 20, this.color});

  final ModernGlyphData glyph;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _GlyphPainter(
        glyph,
        color ?? IconTheme.of(context).color ?? const Color(0xff808080),
      ),
    ),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);

  final ModernGlyphData glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.shortestSide / 24);
    if (glyph.fill.isNotEmpty) {
      canvas.drawPath(modernSvgPath(glyph.fill), Paint()..color = color);
    }
    if (glyph.stroke.isNotEmpty) {
      canvas.drawPath(
        modernSvgPath(glyph.stroke),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = glyph.width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

final _token = RegExp(r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)');

/// Parses the subset of SVG path data the boards use: M L H V C S A Z, absolute
/// and relative. Arc flags must be written as `0`/`1` digits, as in SVG.
Path modernSvgPath(String data) {
  final path = Path();
  final tokens = <String>[];
  var command = '';
  var arcArg = 0;
  for (final match in _token.allMatches(data)) {
    var t = match.group(0)!;
    if (RegExp('[A-Za-z]').hasMatch(t)) {
      command = t.toUpperCase();
      arcArg = 0;
      tokens.add(t);
      continue;
    }
    // Compact arc flags ("0 019.5 4"): split the leading flag digits.
    while (command == 'A' &&
        (arcArg % 7 == 3 || arcArg % 7 == 4) &&
        t.length > 1) {
      tokens.add(t[0]);
      t = t.substring(1);
      arcArg++;
    }
    tokens.add(t);
    arcArg++;
  }

  var i = 0;
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  // Second control point of the previous curve, for `S`.
  double? cx, cy;
  var op = '';
  double read() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Za-z]').hasMatch(tokens[i])) op = tokens[i++];
    final rel = op == op.toLowerCase();
    final dx = rel ? x : 0.0, dy = rel ? y : 0.0;
    double? nextCx, nextCy;
    switch (op.toUpperCase()) {
      case 'M':
        x = read() + dx;
        y = read() + dy;
        path.moveTo(x, y);
        startX = x;
        startY = y;
        // Further pairs are implicit line-tos.
        op = rel ? 'l' : 'L';
      case 'L':
        x = read() + dx;
        y = read() + dy;
        path.lineTo(x, y);
      case 'H':
        x = read() + dx;
        path.lineTo(x, y);
      case 'V':
        y = read() + dy;
        path.lineTo(x, y);
      case 'C':
      case 'S':
        final smooth = op.toUpperCase() == 'S';
        final x1 = smooth ? 2 * x - (cx ?? x) : read() + dx;
        final y1 = smooth ? 2 * y - (cy ?? y) : read() + dy;
        final x2 = read() + dx, y2 = read() + dy;
        x = read() + dx;
        y = read() + dy;
        path.cubicTo(x1, y1, x2, y2, x, y);
        nextCx = x2;
        nextCy = y2;
      case 'A':
        final rx = read(), ry = read(), rotation = read();
        final large = read() == 1, sweep = read() == 1;
        x = read() + dx;
        y = read() + dy;
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: large,
          clockwise: sweep,
        );
      case 'Z':
        path.close();
        x = startX;
        y = startY;
      default:
        throw FormatException('Unsupported path command: $op');
    }
    cx = nextCx;
    cy = nextCy;
  }
  return path;
}
