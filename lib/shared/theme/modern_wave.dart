/// Seek wave of the Modern theme: deterministic pseudo-peaks per track and the
/// «hilo» variant of the player capsule. Owner: Modern theme.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// Bars of the played-track wave on the player board.
const int kModernThreadBars = 90;

/// Board envelope of the wave bars as fractions of the height: from 4 px up to
/// the full height, phase-shifted by [phase].
List<double> modernThreadPeaks(
  int count, {
  required double phase,
  required double height,
}) => [
  for (var i = 0; i < count; i++)
    (4 +
            (height - 4) *
                (math.sin(i * .37 + phase) * math.cos(i * .13 + phase * 2))
                    .abs()) /
        height,
];

/// Stable per-track phase of [modernThreadPeaks].
double modernThreadPhase(String seed) {
  var h = 0x811c9dc5;
  for (final u in seed.codeUnits) {
    h = ((h ^ u) * 0x01000193) & 0xffffffff;
  }
  return (h % 97) / 10 + 1;
}

final _peakCache = <String, List<double>>{};

/// Picos 0..1 deterministas por pista (hash FNV del id): la app no analiza el
/// audio, así que la onda es una pseudo-onda estable, la misma cada vez.
List<double> modernPeaks(String seed, int count) {
  final base = _peakCache.remove(seed) ?? _generate(seed);
  _peakCache[seed] = base;
  while (_peakCache.length > 24) {
    _peakCache.remove(_peakCache.keys.first);
  }
  if (count == base.length) return base;
  return [
    for (var i = 0; i < count; i++)
      base[(i * base.length / math.max(1, count)).floor().clamp(
        0,
        base.length - 1,
      )],
  ];
}

const _peakBase = 256;

List<double> _generate(String seed) {
  var h = 0x811c9dc5;
  for (final u in seed.codeUnits) {
    h = ((h ^ u) * 0x01000193) & 0xffffffff;
  }
  final rnd = math.Random(h);
  final p1 = rnd.nextDouble() * math.pi * 2;
  final p2 = rnd.nextDouble() * math.pi * 2;
  final f1 = 2 + rnd.nextInt(3), f2 = 7 + rnd.nextInt(5);
  return [
    for (var i = 0; i < _peakBase; i++)
      () {
        final t = i / _peakBase;
        final env =
            .55 +
            .25 * math.sin(t * math.pi * f1 + p1) +
            .12 * math.sin(t * math.pi * f2 + p2);
        final edge = math.min(1.0, math.min(t, 1 - t) * 14 + .35);
        return ((env + (rnd.nextDouble() - .5) * .5) * edge).clamp(.08, 1.0);
      }(),
  ];
}

/// Barra de búsqueda en forma de onda: azul = reproducido, resto blanco 24 %.
/// Sustituye al slider. Arrastrar o tocar mueve la posición; `onSeek` solo se
/// llama al soltar (no por fotograma). Sin `onSeek` es solo visual.
class ModernWaveSeekBar extends StatefulWidget {
  const ModernWaveSeekBar({
    super.key,
    required this.progress,
    required this.seed,
    this.onSeek,
    this.height = 32,
    this.barWidth = 3,
    this.gap = 2,
    this.peaks,
    this.semanticsLabel = 'Posición de la pista',
    this.activeColor,
    this.restColor,
    this.thread = false,
  });

  /// Board style of the player capsule: [modernThreadPeaks] spread over at
  /// most [kModernThreadBars] bars, a light playhead bar and grey rest.
  final bool thread;

  /// 0..1.
  final double progress;

  /// Identificador de la pista (semilla de la pseudo-onda).
  final String seed;
  final ValueChanged<double>? onSeek;
  final double height, barWidth, gap;

  /// Picos reales si existen; si no, los deterministas de [seed].
  final List<double>? peaks;
  final String semanticsLabel;
  final Color? activeColor, restColor;

  @override
  State<ModernWaveSeekBar> createState() => _ModernWaveSeekBarState();
}

class _ModernWaveSeekBarState extends State<ModernWaveSeekBar> {
  double? _drag;

  double _fraction(double dx, double width) =>
      width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final seek = widget.onSeek;
    final value = (_drag ?? widget.progress).clamp(0.0, 1.0);
    return Semantics(
      slider: true,
      label: widget.semanticsLabel,
      value: '${(value * 100).round()} %',
      increasedValue: '${((value + .05).clamp(0.0, 1.0) * 100).round()} %',
      decreasedValue: '${((value - .05).clamp(0.0, 1.0) * 100).round()} %',
      onIncrease: seek == null
          ? null
          : () => seek((widget.progress + .05).clamp(0.0, 1.0)),
      onDecrease: seek == null
          ? null
          : () => seek((widget.progress - .05).clamp(0.0, 1.0)),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth.isFinite ? box.maxWidth : 240.0;
            final fit = math.max(
              8,
              ((width + widget.gap) / (widget.barWidth + widget.gap)).floor(),
            );
            final n = widget.thread ? math.min(kModernThreadBars, fit) : fit;
            final barWidth = widget.thread
                ? math.max(1.0, (width - (n - 1) * widget.gap) / n)
                : widget.barWidth;
            final peaks = widget.peaks != null && widget.peaks!.length == n
                ? widget.peaks!
                : widget.thread
                ? modernThreadPeaks(
                    n,
                    phase: modernThreadPhase(widget.seed),
                    height: widget.height,
                  )
                : modernPeaks(widget.seed, n);
            return MouseRegion(
              cursor: seek == null
                  ? MouseCursor.defer
                  : SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: seek == null
                    ? null
                    : (d) => seek(_fraction(d.localPosition.dx, width)),
                onHorizontalDragStart: seek == null
                    ? null
                    : (d) => setState(
                        () => _drag = _fraction(d.localPosition.dx, width),
                      ),
                onHorizontalDragUpdate: seek == null
                    ? null
                    : (d) => setState(
                        () => _drag = _fraction(d.localPosition.dx, width),
                      ),
                onHorizontalDragEnd: seek == null
                    ? null
                    : (_) {
                        final v = _drag;
                        setState(() => _drag = null);
                        if (v != null) seek(v);
                      },
                onHorizontalDragCancel: seek == null
                    ? null
                    : () => setState(() => _drag = null),
                child: SizedBox(
                  height: widget.height,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _WavePainter(
                      peaks: peaks,
                      value: value,
                      barWidth: barWidth,
                      gap: widget.gap,
                      playhead: widget.thread ? c.text : null,
                      active: widget.activeColor ?? c.accent,
                      rest:
                          widget.restColor ??
                          (widget.thread
                              ? c.text3.withValues(alpha: .5)
                              : c.text.withValues(alpha: c.dark ? .24 : .2)),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.peaks,
    required this.value,
    required this.barWidth,
    required this.gap,
    required this.active,
    required this.rest,
    this.playhead,
  });

  final List<double> peaks;
  final double value, barWidth, gap;
  final Color active, rest;
  final Color? playhead;

  @override
  void paint(Canvas canvas, Size size) {
    final n = peaks.length;
    final step = n <= 1 ? 0.0 : (size.width - barWidth) / (n - 1);
    final paint = Paint();
    final cut = value * n;
    for (var i = 0; i < n; i++) {
      final h = math.max(barWidth, peaks[i] * size.height);
      final x = i * step;
      paint.color = playhead != null && i == cut.floor()
          ? playhead!
          : i < cut
          ? active
          : rest;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - h) / 2, barWidth, h),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.value != value ||
      old.peaks != peaks ||
      old.active != active ||
      old.rest != rest ||
      old.playhead != playhead ||
      old.barWidth != barWidth;
}
