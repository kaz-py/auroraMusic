import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Warm white over ink (black pill text; independent of the theme mode).
const _cream = Color(0xfffffdf8);

/// Square cover with a 2 px ink border, [radius] corners and, with [shadow],
/// the card's hard shadow.
class SlushCover extends StatelessWidget {
  const SlushCover({
    super.key,
    required this.track,
    required this.side,
    this.radius = SlushRadius.r24,
    this.shadow = false,
  });
  final Track? track;
  final double side;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final t = track;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.fromBorderSide(p.border),
        color: p.inset,
        boxShadow: shadow ? p.shadowsFor(SlushElevation.card) : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(math.max(0, radius - 2)),
        child: SizedBox.square(
          dimension: side,
          child: t == null
              ? Icon(Icons.music_note_rounded, size: side * .4, color: p.ink2)
              : Artwork(track: t, size: side, radius: 0),
        ),
      ),
    );
  }
}

/// Tappable cover with title and artist below (the «Para ti» grid).
class SlushCoverTile extends StatelessWidget {
  const SlushCoverTile({
    super.key,
    required this.track,
    required this.width,
    required this.onTap,
    this.radius = SlushRadius.r24,
    this.angle = 0,
  });
  final Track track;
  final double width;
  final VoidCallback onTap;
  final double radius;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Transform.rotate(
            angle: angle,
            child: SlushPressable(
              onTap: onTap,
              radius: radius,
              elevation: SlushElevation.card,
              semanticLabel: 'Reproducir ${track.title}',
              child: SlushCover(track: track, side: width, radius: radius),
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: slushHeadline(16, height: 1.2, color: p.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.ink2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tappable circle with an ink border and control shadow.
class SlushHomeCircle extends StatelessWidget {
  const SlushHomeCircle({
    super.key,
    required this.size,
    required this.fill,
    required this.icon,
    required this.label,
    required this.onTap,
    this.fg = Slush.ink,
  });
  final double size;
  final Color fill;
  final Color fg;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SlushPressable(
    onTap: onTap,
    semanticLabel: label,
    child: Tooltip(
      message: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.fromBorderSide(context.slush.border),
        ),
        child: SizedBox.square(
          dimension: size,
          child: Icon(icon, size: size * .5, color: fg),
        ),
      ),
    ),
  );
}

/// Paper pill (or [fill]) with bold text and an ink border.
class SlushHomePill extends StatelessWidget {
  const SlushHomePill(this.label, this.onTap, {super.key, this.icon});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    return SlushPressable(
      onTap: onTap,
      semanticLabel: label,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: p.paper,
          shape: StadiumBorder(side: p.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: p.ink),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Informational pill: ink with cream text (or [fill]/[fg]).
class SlushHomeTag extends StatelessWidget {
  const SlushHomeTag(
    this.label, {
    super.key,
    this.fill = Slush.ink,
    this.fg = _cream,
    this.mono = false,
  });
  final String label;
  final Color fill, fg;
  final bool mono;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Text(
        label,
        style: mono
            ? slushMono(13, color: fg)
            : TextStyle(
                fontSize: 13,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
      ),
    ),
  );
}

BoxDecoration slushHomeCardDecoration(BuildContext context, Color fill) {
  final p = context.slush;
  return BoxDecoration(
    color: fill,
    borderRadius: BorderRadius.circular(SlushRadius.r32),
    border: Border.fromBorderSide(p.borderSoft),
    boxShadow: p.shadowsFor(SlushElevation.card),
  );
}
