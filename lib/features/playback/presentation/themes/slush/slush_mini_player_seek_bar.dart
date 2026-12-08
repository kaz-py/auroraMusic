import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_look.dart';

/// Mobile: thin 4 px bar. Desktop: 12 px track and 22 px knob.
const double _kBar = 4, _kTrack = 12, _kKnob = 22;

/// Draggable progress strip (the bar is centred). Taller than the bar so it is
/// easy to hit with the mouse.
const double _kSeekHit = 32;

/// Knob size and bar thickness while the pointer is over them.
const double _kKnobHover = 24, _kTrackHover = 14;

/// Segmented progress. With [canSeek] it is draggable (tap or drag moves the
/// knob; `seek` is called on release) and wins over track swipes within the
/// strip. Without permission it is display-only.
class SlushMiniSeekBar extends StatefulWidget {
  const SlushMiniSeekBar({
    super.key,
    required this.progress,
    required this.canSeek,
    required this.thin,
    required this.look,
    required this.onSeek,
  });

  final double progress;
  final bool canSeek, thin;
  final SlushMiniPlayerLook look;
  final ValueChanged<double> onSeek;

  @override
  State<SlushMiniSeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SlushMiniSeekBar> {
  double? _drag;
  bool _hover = false;

  double _at(Offset local) {
    final w = context.size?.width ?? 0;
    return w <= 0 ? 0 : (local.dx / w).clamp(0.0, 1.0);
  }

  void _commit(double fraction) {
    setState(() => _drag = null);
    widget.onSeek(fraction);
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final value = (_drag ?? widget.progress).clamp(0.0, 1.0);
    final percent = '${(value * 100).round()} %';
    // Hovering (or dragging) grows the bar and knob.
    final active = widget.canSeek && (_hover || _drag != null);
    final bar = ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: active ? 1.0 : 0.0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 120),
        builder: (context, grow, _) => CustomPaint(
          size: Size.fromHeight(
            widget.thin ? 10 : (widget.canSeek ? _kKnobHover : _kKnob),
          ),
          painter: _SmoothBarPainter(
            progress: value,
            thin: widget.thin,
            grow: grow,
            filled: look.barFilled,
            empty: look.barEmpty,
            knobFill: look.knobFill,
            knobStroke: look.knobStroke,
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      label: 'Progreso',
      value: percent,
      increasedValue: percent,
      decreasedValue: percent,
      onIncrease: widget.canSeek
          ? () => widget.onSeek((widget.progress + .05).clamp(0.0, 1.0))
          : null,
      onDecrease: widget.canSeek
          ? () => widget.onSeek((widget.progress - .05).clamp(0.0, 1.0))
          : null,
      child: widget.canSeek
          ? MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapUp: (d) => _commit(_at(d.localPosition)),
                onHorizontalDragStart: (d) =>
                    setState(() => _drag = _at(d.localPosition)),
                onHorizontalDragUpdate: (d) =>
                    setState(() => _drag = _at(d.localPosition)),
                onHorizontalDragEnd: (_) => _commit(_drag ?? widget.progress),
                onHorizontalDragCancel: () => setState(() => _drag = null),
                child: SizedBox(
                  height: _kSeekHit,
                  child: Center(child: bar),
                ),
              ),
            )
          : bar,
    );
  }
}

/// Smooth progress. Desktop: 12 px cream track with an outline, violet fill
/// and 22 px lime knob; mobile: 4 px line with no knob. Paints only.
class _SmoothBarPainter extends CustomPainter {
  const _SmoothBarPainter({
    required this.progress,
    required this.thin,
    required this.filled,
    required this.empty,
    required this.knobFill,
    required this.knobStroke,
    this.grow = 0,
  });

  final double progress;
  final bool thin;
  final Color filled, empty, knobFill, knobStroke;

  /// 0 at rest, 1 while hovered: thickens the track and knob.
  final double grow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = progress.clamp(0.0, 1.0);
    if (thin) {
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, (h - _kBar) / 2, w, _kBar),
        const Radius.circular(_kBar / 2),
      );
      canvas.drawRRect(r, Paint()..color = empty);
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(0, 0, w * p, h))
        ..drawRRect(r, Paint()..color = filled)
        ..restore();
      return;
    }
    final trackH = lerpDouble(_kTrack, _kTrackHover, grow)!;
    final knob = lerpDouble(_kKnob, _kKnobHover, grow)!;
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, (h - trackH) / 2, w, trackH),
      Radius.circular(trackH / 2),
    );
    final paint = Paint()..color = empty;
    canvas.drawRRect(track, paint);
    final cx = knob / 2 + p * (w - knob);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, cx, h))
      ..drawRRect(track, paint..color = filled)
      ..restore();
    canvas.drawRRect(
      track.deflate(1),
      paint
        ..color = knobStroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    paint.style = PaintingStyle.fill;
    final c = Offset(cx, h / 2);
    canvas.drawCircle(c, knob / 2, paint..color = knobFill);
    canvas.drawCircle(
      c,
      knob / 2 - 1,
      paint
        ..color = knobStroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SmoothBarPainter old) =>
      old.progress != progress ||
      old.thin != thin ||
      old.grow != grow ||
      old.filled != filled ||
      old.empty != empty ||
      old.knobFill != knobFill ||
      old.knobStroke != knobStroke;
}
