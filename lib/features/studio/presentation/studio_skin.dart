import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';

/// Colors and shapes of the Studio screen for the current theme.
///
/// The layout is shared; each theme only changes tokens. Modern paints no card
/// backgrounds at all, which is why [fillsPanels] exists.
@immutable
class StudioSkin {
  const StudioSkin({
    required this.panel,
    required this.border,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.well,
    required this.live,
    required this.radius,
    required this.borderWidth,
    required this.fillsPanels,
    required this.titleFont,
    required this.uiFont,
    required this.monoFont,
  });

  final Color panel;
  final Color border;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color well;
  final Color live;
  final BorderRadius radius;
  final double borderWidth;
  final bool fillsPanels;
  final String titleFont;
  final String uiFont;
  final String monoFont;

  static StudioSkin of(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return switch (themeKindOf(context)) {
      AuroraThemeKind.atelier => StudioSkin(
        panel: colors.surfaceContainerLowest,
        border: colors.outlineVariant,
        ink: colors.onSurface,
        muted: colors.onSurfaceVariant,
        accent: colors.primary,
        onAccent: colors.onPrimary,
        well: colors.surfaceContainerHigh,
        live: colors.primary,
        radius: BorderRadius.circular(4),
        borderWidth: 1,
        fillsPanels: true,
        titleFont: 'Newsreader',
        uiFont: 'Plus Jakarta Sans',
        monoFont: 'monospace',
      ),
      AuroraThemeKind.modern => StudioSkin(
        panel: Colors.transparent,
        border: colors.outlineVariant.withValues(alpha: .72),
        ink: colors.onSurface,
        muted: Tracky.slate,
        accent: colors.primary,
        onAccent: colors.onPrimary,
        well: colors.surfaceContainerLow,
        live: Tracky.coral,
        radius: BorderRadius.circular(14),
        borderWidth: 1,
        fillsPanels: false,
        titleFont: 'Inter',
        uiFont: 'Inter',
        monoFont: 'DM Mono',
      ),
      AuroraThemeKind.brasa => const StudioSkin(
        panel: Brasa.graphite,
        border: Brasa.ash,
        ink: Brasa.cream,
        muted: Brasa.steel,
        accent: Brasa.ember,
        onAccent: Brasa.onEmber,
        well: Brasa.void_,
        live: Brasa.ember,
        radius: BorderRadius.all(Radius.circular(6)),
        borderWidth: 1,
        fillsPanels: true,
        titleFont: 'Fraunces',
        uiFont: 'Inter',
        monoFont: 'DM Mono',
      ),
      AuroraThemeKind.slush => StudioSkin(
        panel: context.slush.paper,
        border: context.slush.line,
        ink: context.slush.ink,
        muted: context.slush.ink2,
        accent: context.slush.violetAccent,
        onAccent: Slush.onViolet,
        well: context.slush.inset,
        live: Slush.orange,
        radius: BorderRadius.circular(16),
        borderWidth: 2,
        fillsPanels: true,
        titleFont: 'Bricolage Grotesque',
        uiFont: 'DM Sans',
        monoFont: 'DM Mono',
      ),
    };
  }

  BoxDecoration panelDecoration() => BoxDecoration(
    color: fillsPanels ? panel : null,
    border: Border.all(color: border, width: borderWidth),
    borderRadius: radius,
  );

  TextStyle title(double size) => TextStyle(
    fontFamily: titleFont,
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: ink,
  );

  TextStyle label(double size, {Color? color, FontWeight? weight}) => TextStyle(
    fontFamily: uiFont,
    fontSize: size,
    fontWeight: weight ?? FontWeight.w500,
    color: color ?? muted,
  );

  TextStyle mono(double size, {Color? color, FontWeight? weight}) => TextStyle(
    fontFamily: monoFont,
    fontSize: size,
    fontWeight: weight ?? FontWeight.w600,
    color: color ?? ink,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
