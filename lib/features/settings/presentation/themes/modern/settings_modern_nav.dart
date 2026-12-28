import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// Height of one navigation entry (board: 44 px).
const _navItemHeight = 44.0;
const _navItemRadius = 12.0;
const _navIconSize = 20.0;

/// Title size of the navigation heading.
const _navTitleSize = 36.0;

/// One entry of the settings navigation.
class ModernNavItem {
  const ModernNavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
}

/// Side navigation of the Modern settings: the «Ajustes» heading and one
/// entry per group. Entries stack in a column on wide layouts and wrap on
/// narrow ones.
class ModernSettingsNav extends StatelessWidget {
  const ModernSettingsNav({
    super.key,
    required this.items,
    required this.stacked,
  });

  final List<ModernNavItem> items;

  /// One entry per line, as wide as the column.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final rows = [
      for (final item in items) _NavRow(item: item, expand: stacked),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 0, 18),
            child: Text(
              'Ajustes',
              style: Cristal.ui(
                _navTitleSize,
                weight: 800,
                color: c.text,
                tracking: -.025,
                height: 1,
              ),
            ),
          ),
        ),
        if (stacked)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows) ...[row, const SizedBox(height: 2)],
            ],
          )
        else
          Wrap(spacing: 8, runSpacing: 8, children: rows),
      ],
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({required this.item, required this.expand});

  final ModernNavItem item;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final color = item.selected ? c.accent : c.text2;
    return Semantics(
      button: true,
      selected: item.selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(_navItemRadius),
        onTap: item.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: _navItemHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_navItemRadius),
            border: Border.all(
              color: item.selected ? c.accent : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(item.icon, size: _navIconSize, color: color),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  item.label,
                  style: Cristal.ui(15, weight: 600, color: color, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
