import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/slush_decor.dart';

/// Chip used across search and settings. Ghost/Modern/Slush get their own
/// styling; [swatch] shows a real colour dot and [auto] the automatic mode.
class ShellChip extends StatelessWidget {
  const ShellChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.swatch,
    this.auto = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? swatch;
  final bool auto;

  /// Colour dot of an accent chip (the actual colour) or, for «Automatic», a
  /// star: each option is recognisable without reading its name.
  Widget? _swatch(Color? color, bool auto, Color ring) {
    if (color == null && !auto) return null;
    if (auto) return Icon(Icons.auto_awesome, size: 16, color: ring);
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isBrasa(context)) {
      final dot = _swatch(swatch, auto, selected ? Brasa.void_ : Brasa.cloud);
      return ChoiceChip(
        avatar: dot,
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: Brasa.cream,
        backgroundColor: Brasa.graphite,
        // Visible outline even when unselected (otherwise the chip blends into
        // the card); selected, thick and in the accent colour.
        side: BorderSide(
          color: selected ? (swatch ?? Brasa.accent) : Brasa.steel,
          width: selected ? 2.5 : 1,
        ),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: selected ? Brasa.void_ : Brasa.cream,
        ),
        onSelected: (_) => onTap(),
      );
    }
    // Slush: its own 44 px chip; the base theme uses the theme chip. Accent
    // chips are filled with their colour.
    if (isSlush(context)) {
      return SlushChip(
        label,
        selected: selected,
        color: swatch ?? Slush.yellow,
        icon: auto ? Icons.auto_awesome : null,
        onTap: onTap,
      );
    }
    final colors = Theme.of(context).colorScheme;
    final dot = _swatch(
      swatch,
      auto,
      selected && isModern(context) ? colors.onPrimary : colors.onSurface,
    );
    if (!isModern(context)) {
      return ChoiceChip(
        avatar: dot,
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      );
    }
    return ChoiceChip(
      avatar: dot,
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: colors.primary,
      backgroundColor: colors.surfaceContainerHighest,
      side: BorderSide(color: colors.outline, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w500,
        color: selected ? colors.onPrimary : colors.onSurface,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
