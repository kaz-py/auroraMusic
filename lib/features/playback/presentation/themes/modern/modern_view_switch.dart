/// «Portada / Vinilo / Casete» segmented control of the Modern player: a thin
/// bordered pill with the selected view outlined in the accent colour.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// View ids understood by `PlayerScope.setModernView`.
const int kModernViewCover = 0, kModernViewVinyl = 1, kModernViewCassette = 2;

class ModernViewSwitch extends StatelessWidget {
  const ModernViewSwitch({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final int selected;
  final ValueChanged<int> onSelect;

  static const _items = [
    (kModernViewCover, 'Portada', Icons.image_outlined),
    (kModernViewVinyl, 'Vinilo', Icons.album_outlined),
    (kModernViewCassette, 'Casete', Icons.sd_card_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return DecoratedBox(
      key: const ValueKey('modern-view-picker'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (id, label, icon) in _items)
              Semantics(
                button: true,
                selected: selected == id,
                label: 'Ver ${label.toLowerCase()}',
                excludeSemantics: true,
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelect(id),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: ShapeDecoration(
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: selected == id ? c.accent : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 16,
                          color: selected == id ? c.accent : c.text2,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          label,
                          style: Cristal.ui(
                            14,
                            weight: 600,
                            color: selected == id ? c.accent : c.text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
