import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';

Color slushScreenColor(Color accent, {bool dark = false}) {
  if (!dark) return Slush.lilacHero;
  final h = HSLColor.fromColor(accent);
  final tint = HSLColor.fromAHSL(1, h.hue, .45, .30).toColor();
  return Color.lerp(SlushPalette.dark.screen, tint, .10)!;
}

/// Formats a duration as `m:ss`.
String slushClock(Duration d) =>
    '${d.inSeconds ~/ 60}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Small uppercase label used by player tabs, pills and chips.
const slushLabelStyle = TextStyle(
  fontFamily: 'Inter',
  fontSize: 12,
  fontWeight: FontWeight.w800,
  letterSpacing: .3,
  color: Slush.ink,
);

/// Time readout with tabular figures so the digits do not jitter.
TextStyle slushTimeStyle(BuildContext context) => TextStyle(
  fontFamily: 'Inter',
  fontSize: 13,
  fontWeight: FontWeight.w800,
  fontFeatures: const [FontFeature.tabularFigures()],
  color: context.slush.ink,
);

/// [slushLabelStyle] in the theme ink, for paper and screen backgrounds.
TextStyle slushInkLabel(BuildContext context) =>
    slushLabelStyle.copyWith(color: context.slush.ink);

/// Whether the current theme is dark.
bool slushIsDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Touch target: 44 below 900 px; 36 on desktop (fine pointer).
double slushTouch(BuildContext context) =>
    MediaQuery.sizeOf(context).width < Breakpoints.medium
    ? SlushControl.touch
    : 36;

/// Papel claro: figuras decorativas de la etiqueta del disco (no son texto ni
/// fondo de texto).
final slushPaperLight = SlushPalette.light.paper;
