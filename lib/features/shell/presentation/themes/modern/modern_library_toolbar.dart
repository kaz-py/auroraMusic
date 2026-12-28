import 'package:flutter/material.dart';

import 'package:aurora_music/features/library/presentation/playlist_views/playlist_view_mode.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';

/// Playlist ordering offered by the library toolbar.
enum ModernLibrarySort {
  recent('Más recientes'),
  az('A-Z'),
  za('Z-A');

  const ModernLibrarySort(this.label);
  final String label;
}

/// Which playlists the library shows.
enum ModernLibraryFilter {
  all('Todo'),
  lists('Listas'),
  albums('Álbumes'),
  downloaded('Descargado');

  const ModernLibraryFilter(this.label);
  final String label;
}

/// Content width from which the toolbar fits in a single row.
const _singleRowWidth = 900.0;

/// Filter chips, search field, sort menu and view switcher (covers / crate /
/// cassettes).
class ModernLibraryToolbar extends StatelessWidget {
  const ModernLibraryToolbar({
    super.key,
    required this.filter,
    required this.onFilter,
    required this.sort,
    required this.onQuery,
    required this.onSort,
    required this.onMode,
  });

  final ModernLibraryFilter filter;
  final ValueChanged<ModernLibraryFilter> onFilter;
  final ModernLibrarySort sort;
  final ValueChanged<String> onQuery;
  final ValueChanged<ModernLibrarySort> onSort;
  final ValueChanged<PlaylistViewMode> onMode;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final f in ModernLibraryFilter.values)
          ModernChip(
            label: f.label,
            selected: f == filter,
            onTap: () => onFilter(f),
          ),
      ],
    );
    final search = Container(
      height: 40,
      width: 200,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: pal.border),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 16, color: pal.text3),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              cursorColor: pal.accent,
              style: Cristal.ui(14, weight: 500, color: pal.text),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'Buscar en tu biblioteca',
                hintStyle: Cristal.ui(14, weight: 500, color: pal.text3),
              ),
              onChanged: onQuery,
            ),
          ),
        ],
      ),
    );
    final sortButton = PopupMenuButton<ModernLibrarySort>(
      tooltip: 'Ordenar: ${sort.label}',
      initialValue: sort,
      onSelected: onSort,
      itemBuilder: (_) => [
        for (final s in ModernLibrarySort.values)
          PopupMenuItem(value: s, child: Text(s.label)),
      ],
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: pal.border),
        ),
        child: Icon(Icons.swap_vert, size: 16, color: pal.text2),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final controls = <Widget>[
          search,
          sortButton,
          _ViewSwitcher(onMode: onMode),
        ];
        if (box.maxWidth >= _singleRowWidth) {
          return Row(
            children: [
              chips,
              const Spacer(),
              for (final (i, w) in controls.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                w,
              ],
            ],
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [chips, ...controls],
        );
      },
    );
  }
}

class _ViewSwitcher extends StatelessWidget {
  const _ViewSwitcher({required this.onMode});

  final ValueChanged<PlaylistViewMode> onMode;

  static const _modes = <(PlaylistViewMode, String, IconData)>[
    (PlaylistViewMode.normal, 'Portadas', Icons.grid_view),
    (PlaylistViewMode.crate, 'Cajón', Icons.inventory_2_outlined),
    (PlaylistViewMode.cassettes, 'Casetes', Icons.album_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final labels = MediaQuery.sizeOf(context).width >= 900;
    return ValueListenableBuilder<PlaylistViewMode>(
      valueListenable: playlistViewMode,
      builder: (context, current, _) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (mode, label, icon) in _modes)
              _ViewButton(
                label: label,
                icon: icon,
                showLabel: labels,
                selected: current == mode,
                onTap: () => onMode(mode),
              ),
          ],
        ),
      ),
    );
  }
}

class _ViewButton extends StatelessWidget {
  const _ViewButton({
    required this.label,
    required this.icon,
    required this.showLabel,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool showLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final color = selected ? pal.accent : pal.text2;
    return Tooltip(
      message: showLabel ? '' : label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? pal.accent : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: color),
                if (showLabel) ...[
                  const SizedBox(width: 8),
                  Text(label, style: Cristal.ui(14, weight: 600, color: color)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
