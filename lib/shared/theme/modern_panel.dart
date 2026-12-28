import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// Scroll end that clears the floating player and its up-next capsules.
const double kModernPlayerClearance = 200;

/// Padding of a Modern board page. On desktop the player capsule floats over
/// the page, so the bottom leaves room to scroll past it.
EdgeInsets modernPagePadding(double width) {
  final wide = width >= 700;
  final side = wide ? 48.0 : 16.0;
  return EdgeInsets.fromLTRB(
    side,
    wide ? 24 : 16,
    side,
    wide ? kModernPlayerClearance : 24,
  );
}

/// Outlined card of the Modern theme: thin border, no fill.
class ModernPanel extends StatelessWidget {
  const ModernPanel({
    super.key,
    required this.child,
    this.radius = 20,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Cristal.of(context).border),
    ),
    child: child,
  );
}

/// Small outlined status badge; [color] tints both border and text.
class ModernPill extends StatelessWidget {
  const ModernPill(
    this.label, {
    super.key,
    this.color,
    this.icon,
    this.dot = false,
    this.expand = false,
  });

  final String label;
  final Color? color;
  final IconData? icon;
  final bool dot;

  /// Fills the available width with a taller badge.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final fg = color ?? c.text2;
    return Container(
      constraints: BoxConstraints(minHeight: expand ? 28 : 24),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color ?? c.border),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(shape: BoxShape.circle, color: fg),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cristal.ui(11.5, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact selectable chip whose label shrinks with an ellipsis. Selected
/// chips use the accent border and show a check.
class ModernToggleChip extends StatelessWidget {
  const ModernToggleChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.leading,
    this.checkFirst = false,
    this.centered = false,
    this.height = 28,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final Widget? leading;

  /// Draws the selection check before the label instead of after it.
  final bool checkFirst;

  /// Centers the content, for chips stretched to a fixed width.
  final bool centered;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final fg = selected ? c.accent : c.text2;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          padding: EdgeInsets.fromLTRB(leading == null ? 10 : 6, 4, 10, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: selected ? c.accent : c.border),
          ),
          child: Row(
            mainAxisSize: centered ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 7)],
              if (selected && checkFirst) ...[
                Icon(Icons.check, size: 14, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Cristal.ui(12, color: fg),
                ),
              ),
              if (selected && !checkFirst && !centered) ...[
                const SizedBox(width: 6),
                Icon(Icons.check, size: 14, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Borderless 32 px icon button of the board lists.
class ModernIconButton extends StatelessWidget {
  const ModernIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 17,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onPressed,
      child: SizedBox.square(
        dimension: 32,
        child: Icon(icon, size: size, color: Cristal.of(context).text2),
      ),
    ),
  );
}

/// Pill-shaped segmented control. A null [onSelect] makes it a read-only
/// indicator of the current value.
class ModernSegmented extends StatelessWidget {
  const ModernSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Wrap(
        spacing: 2,
        children: [
          for (final (i, label) in labels.indexed)
            Semantics(
              button: onSelect != null,
              selected: i == selected,
              child: InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: onSelect == null ? null : () => onSelect!(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 34),
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(
                      color: i == selected ? c.accent : Colors.transparent,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        label,
                        style: Cristal.ui(
                          13,
                          color: i == selected ? c.accent : c.text2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Page heading (44 px title and subtitle) with its actions on the right;
/// the actions wrap below the title on narrow widths.
class ModernPageTitle extends StatelessWidget {
  const ModernPageTitle({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  final String title, subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Cristal.ui(
                    44,
                    weight: 800,
                    color: c.text,
                    tracking: -.03,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: Cristal.ui(15, weight: 500, color: c.text2),
              ),
            ],
          ),
          if (actions.isNotEmpty)
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
        ],
      ),
    );
  }
}
