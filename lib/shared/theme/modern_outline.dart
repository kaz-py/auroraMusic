import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// Outlined chip of the Modern theme: thin border, no fill. Selected chips
/// switch the border and text to the accent.
class ModernChip extends StatelessWidget {
  const ModernChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
    this.width,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final IconData? icon;

  /// Fixed width for icon-only chips (the label becomes the tooltip).
  final double? width;

  static const double height = 36;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final color = selected ? c.accent : c.text2;
    final iconOnly = width != null;
    final body = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) Icon(icon, size: 16, color: color),
        if (icon != null && !iconOnly) const SizedBox(width: 8),
        if (!iconOnly)
          Text(label, style: Cristal.ui(14, weight: 600, color: color)),
      ],
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: iconOnly ? label : '',
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            height: height,
            width: width,
            padding: iconOnly
                ? null
                : const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: selected ? c.accent : c.border),
            ),
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Outlined button of the Modern theme (no fill); [primary] uses the accent.
class ModernOutlineButton extends StatelessWidget {
  const ModernOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.height = 44,
    this.iconOnly = false,
    this.foreground,
    this.radius = 12,
    this.fontSize = 15,
    this.padding,
  });

  final String label;
  final VoidCallback? onPressed;
  final double radius, fontSize;

  /// Horizontal padding; by default it follows [height].
  final double? padding;

  /// Overrides the content color (danger or accent text); the border follows
  /// [primary] only.
  final Color? foreground;
  final IconData? icon;
  final bool primary;
  final double height;

  /// Square button showing only the icon; [label] becomes the tooltip.
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final enabled = onPressed != null;
    final color = !enabled
        ? c.text3
        : primary
        ? foreground ?? c.accent
        : foreground ?? c.text;
    return Tooltip(
      message: iconOnly ? label : '',
      child: Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onPressed,
          child: Container(
            height: height,
            width: iconOnly ? height : null,
            padding: iconOnly
                ? null
                : EdgeInsets.symmetric(
                    horizontal: padding ?? (height > 44 ? 24 : 20),
                  ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: enabled && primary ? c.accent : c.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) Icon(icon, size: fontSize + 3, color: color),
                if (icon != null && !iconOnly) const SizedBox(width: 8),
                if (!iconOnly)
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cristal.ui(fontSize, weight: 700, color: color),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Section heading used by the Modern pages (22 px, weight 800).
class ModernSectionTitle extends StatelessWidget {
  const ModernSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Cristal.ui(22, weight: 800, color: Cristal.of(context).text),
  );
}
