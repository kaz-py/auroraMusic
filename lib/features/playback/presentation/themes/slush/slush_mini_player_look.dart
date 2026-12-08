import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';

/// Fully resolved colours for the bar's look.
class SlushMiniPlayerLook {
  const SlushMiniPlayerLook({
    required this.fill,
    required this.stroke,
    required this.fg,
    required this.sub,
    required this.accent,
    required this.playFill,
    required this.playIcon,
    required this.barFilled,
    required this.barEmpty,
    required this.knobFill,
    required this.knobStroke,
    required this.heartFill,
  });

  final Color fill, stroke, fg, sub, accent;
  final Color playFill, playIcon;
  final Color barFilled, barEmpty, knobFill, knobStroke;
  final Color? heartFill;

  factory SlushMiniPlayerLook.of(BuildContext context, {required bool wide}) {
    final p = context.slush;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark ? p.raised : (wide ? p.paper : Slush.lilacHero);
    return SlushMiniPlayerLook(
      fill: fill,
      stroke: p.line,
      fg: p.ink,
      // On lilac the secondary colour rises to full ink (AA contrast).
      sub: dark || wide ? p.ink2 : Slush.ink,
      accent: p.violetAccent,
      playFill: Slush.lime,
      playIcon: Slush.ink,
      barFilled: wide ? (dark ? p.violetAccent : Slush.violet) : p.ink,
      barEmpty: wide
          ? p.inset
          : Color.alphaBlend(
              (dark ? p.line : Slush.ink).withAlpha(dark ? 80 : 56),
              fill,
            ),
      knobFill: Slush.lime,
      knobStroke: Slush.ink,
      heartFill: dark ? null : p.paper,
    );
  }
}
