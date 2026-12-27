import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:aurora_music/features/playback/domain/eq_model.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_eq_format.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// Insets of the plot inside the card, as drawn by the board.
const _plotLeft = 56.0;
const _plotRight = 24.0;
const _plotTop = 24.0;
const _plotBottom = 36.0;

const _handle = 32.0;
const _smallHandle = 24.0;
const _smallWidth = 480.0;
const _barGap = 3.0;

/// Frequencies labelled under the plot.
const _marks = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];

/// Centre of spectrum bar `i` of `n`, in Hz (the mixer's bands).
double _barHz(double i, int n) => 93.75 * math.pow(256, i / n).toDouble();

double _fraction(double hz) =>
    (math.log(hz / eqMinHz) / math.log(eqMaxHz / eqMinHz)).clamp(0.0, 1.0);

/// Response curve over the live spectrum, with one draggable handle per band.
class ModernEqChart extends StatefulWidget {
  const ModernEqChart({
    super.key,
    required this.bands,
    required this.spectrum,
    required this.active,
    required this.selected,
    required this.height,
    required this.onSelect,
    required this.onMove,
    required this.onReset,
  });

  final List<EqBand> bands;
  final ValueListenable<List<double>> spectrum;
  final bool active;
  final int selected;
  final double height;
  final ValueChanged<int> onSelect;

  /// Null when the device has no equalizer.
  final void Function(int index, double frequency, double gainDb)? onMove;
  final ValueChanged<int>? onReset;

  @override
  State<ModernEqChart> createState() => _ModernEqChartState();
}

class _ModernEqChartState extends State<ModernEqChart> {
  final _plot = GlobalKey();

  void _drag(int index, Offset global) {
    final box = _plot.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(global);
    final x = (local.dx / box.size.width).clamp(0.0, 1.0);
    final y = (local.dy / box.size.height).clamp(0.0, 1.0);
    widget.onMove?.call(
      index,
      eqMinHz * math.pow(eqMaxHz / eqMinHz, x).toDouble(),
      ((eqMaxDb - y * (eqMaxDb - eqMinDb)) * 10).round() / 10,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final label = Cristal.mono(12, color: c.text3, tracking: 0, height: 1);
    return Semantics(
      label: 'Curva de respuesta del ecualizador',
      container: true,
      explicitChildNodes: true,
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: c.border),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final plot = Size(
              box.maxWidth - _plotLeft - _plotRight,
              box.maxHeight - _plotTop - _plotBottom,
            );
            final narrow = box.maxWidth < _smallWidth;
            final size = narrow ? _smallHandle : _handle;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  key: _plot,
                  left: _plotLeft,
                  top: _plotTop,
                  width: plot.width,
                  height: plot.height,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _PlotPainter(
                        curve: eqResponseCurve(widget.bands),
                        spectrum: widget.spectrum,
                        pal: c,
                        active: widget.active,
                      ),
                    ),
                  ),
                ),
                for (final (text, top) in [
                  ('+12', 16.0),
                  ('0 dB', _plotTop + plot.height / 2 - 8),
                  ('−12', box.maxHeight - 40),
                ])
                  Positioned(
                    left: 12,
                    top: top,
                    child: ExcludeSemantics(child: Text(text, style: label)),
                  ),
                for (final (i, hz) in _marks.indexed)
                  if (!narrow || i.isEven)
                    Positioned(
                      left: _plotLeft + plot.width * _fraction(hz.toDouble()),
                      bottom: 10,
                      child: FractionalTranslation(
                        translation: const Offset(-.5, 0),
                        child: ExcludeSemantics(
                          child: Text(
                            hz >= 1000 ? '${hz ~/ 1000}k' : '$hz',
                            style: label,
                          ),
                        ),
                      ),
                    ),
                for (final (i, band) in widget.bands.indexed)
                  Positioned(
                    left:
                        _plotLeft +
                        plot.width * _fraction(band.frequency) -
                        size / 2,
                    top:
                        _plotTop +
                        plot.height *
                            (eqMaxDb - band.gainDb) /
                            (eqMaxDb - eqMinDb) -
                        size / 2,
                    child: _handleFor(c, i, band, size),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _handleFor(Cristal c, int i, EqBand band, double size) {
    final selected = i == widget.selected;
    final enabled = widget.onMove != null;
    return Semantics(
      button: true,
      selected: selected,
      label:
          'Banda ${i + 1}: ${modernHzLabel(band.frequency)}, '
          '${modernDbLabel(band.gainDb)}',
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.grab : MouseCursor.defer,
        child: GestureDetector(
          onTapDown: (_) => widget.onSelect(i),
          onDoubleTap: widget.onReset == null ? null : () => widget.onReset!(i),
          // One recognizer per axis, so the page scroll cannot take the drag;
          // the winner still reports the whole position.
          onVerticalDragStart: (_) => widget.onSelect(i),
          onVerticalDragUpdate: enabled
              ? (d) => _drag(i, d.globalPosition)
              : null,
          onHorizontalDragStart: (_) => widget.onSelect(i),
          onHorizontalDragUpdate: enabled
              ? (d) => _drag(i, d.globalPosition)
              : null,
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? c.accent : c.canvas,
              border: Border.all(color: c.accent, width: 2),
              boxShadow: selected
                  ? [BoxShadow(color: c.accentSoft, spreadRadius: 6)]
                  : null,
            ),
            child: ExcludeSemantics(
              child: Text(
                '${i + 1}',
                style: Cristal.ui(
                  12,
                  weight: 700,
                  color: selected ? c.onAccent : c.text,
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

class _PlotPainter extends CustomPainter {
  _PlotPainter({
    required this.curve,
    required this.spectrum,
    required this.pal,
    required this.active,
  }) : super(repaint: spectrum);

  final List<double> curve;
  final ValueListenable<List<double>> spectrum;
  final Cristal pal;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    _paintSpectrum(canvas, size);
    // Dashed ±12 dB lines and a solid 0 dB line.
    final dash = Paint()..color = pal.border;
    for (final y in [.5, h - .5]) {
      for (var x = 0.0; x < w; x += 6) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 3, w), y), dash);
      }
    }
    canvas.drawLine(
      Offset(0, h / 2),
      Offset(w, h / 2),
      Paint()..color = pal.glassHover,
    );
    final path = Path();
    for (var i = 0; i < curve.length; i++) {
      final x = i / (curve.length - 1) * w;
      final db = curve[i].isFinite ? curve[i].clamp(eqMinDb, eqMaxDb) : 0.0;
      final y = (eqMaxDb - db) / (eqMaxDb - eqMinDb) * h;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = active ? pal.accent : pal.text3;
    if (active) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = pal.accent.withValues(alpha: .6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas.drawPath(path, stroke);
  }

  void _paintSpectrum(Canvas canvas, Size size) {
    final values = spectrum.value;
    final n = values.length;
    final paint = Paint()..color = pal.text3.withValues(alpha: .22);
    for (var i = 0; i < n; i++) {
      final v = values[i].isFinite ? values[i].clamp(0.0, 1.0) : 0.0;
      if (v <= 0) continue;
      final left = _fraction(_barHz(i.toDouble(), n)) * size.width;
      final right = _fraction(_barHz(i + 1.0, n)) * size.width;
      if (right - left <= _barGap) continue;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            left,
            size.height * (1 - v),
            right - _barGap,
            size.height,
          ),
          topLeft: const Radius.circular(2),
          topRight: const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PlotPainter old) =>
      !listEquals(old.curve, curve) ||
      old.pal != pal ||
      old.active != active ||
      old.spectrum != spectrum;
}
