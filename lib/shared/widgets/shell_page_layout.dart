import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';

/// Side margin of the shell pages: Slush uses its width-based margin, the rest
/// 24 px.
double shellPagePadding(BuildContext context) => isSlush(context)
    ? SlushSpacing.margin(MediaQuery.sizeOf(context).width)
    : 24;

/// With very large text the body is left with almost no height: the screen
/// scrolls instead of overflowing.
Widget shellScrollIfShort(BuildContext context, Widget column) {
  if (MediaQuery.textScalerOf(context).scale(14) <= 18) return column;
  return LayoutBuilder(
    builder: (_, box) => box.maxHeight >= 480
        ? column
        : SingleChildScrollView(child: SizedBox(height: 480, child: column)),
  );
}

/// Title + subtitle of a settings section, styled per theme.
class ShellSectionTitle extends StatelessWidget {
  const ShellSectionTitle({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: isModern(context)
            ? Theme.of(context).textTheme.titleLarge?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              )
            : Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 6),
      Text(
        subtitle,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ],
  );
}
