import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';

const slushBandColors = [Slush.blue, Slush.mint, Slush.yellow, Slush.lilacHero];

/// Container: `lineSoft` (card); [control] = control border (`line`).
BoxDecoration slushCardDecoration(
  BuildContext context, [
  Color? color,
  double r = SlushRadius.r32,
  bool control = false,
]) => BoxDecoration(
  color: color ?? context.slush.paper,
  borderRadius: BorderRadius.circular(r),
  border: Border.fromBorderSide(
    control ? context.slush.border : context.slush.borderSoft,
  ),
);

/// 44 with a coarse pointer, 32 from desktop up.
double slushMinHeight(BuildContext context) =>
    Breakpoints.isWide(MediaQuery.sizeOf(context).width)
    ? SlushControl.dense
    : SlushControl.touch;

/// Tappable pill: pressed inset, focus ring and a minimum target per width.
Widget slushPillButton(
  BuildContext context, {
  required Widget child,
  required VoidCallback? onTap,
  required Color fill,
  bool outline = true,
  EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
}) => SlushPressable(
  elevation: SlushElevation.none,
  onTap: onTap,
  minSize: slushMinHeight(context),
  child: ConstrainedBox(
    constraints: BoxConstraints(minHeight: slushMinHeight(context)),
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: fill,
        shape: StadiumBorder(
          side: outline ? context.slush.border : BorderSide.none,
        ),
      ),
      child: Padding(
        padding: padding,
        child: Center(widthFactor: 1, child: child),
      ),
    ),
  ),
);

String slushGainLabel(double db) {
  final a = db.abs();
  final s = a % 1 < .05 ? a.round().toString() : a.toStringAsFixed(1);
  final sign = db > .04 ? '+' : (db < -.04 ? '−' : '');
  return '$sign$s dB';
}
