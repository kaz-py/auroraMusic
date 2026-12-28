import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/presentation/playlist_detail_tools.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';

/// Search, artist filter and sort of a playlist. Hidden until asked for from
/// the header menu.
class ModernPlaylistTools extends StatelessWidget {
  const ModernPlaylistTools({
    super.key,
    required this.tracks,
    required this.artist,
    required this.sort,
    required this.onQuery,
    required this.onArtist,
    required this.onSort,
    required this.onClose,
  });

  final List<Track> tracks;
  final String? artist;
  final PlaylistSort sort;
  final ValueChanged<String> onQuery;
  final ValueChanged<String?> onArtist;
  final ValueChanged<PlaylistSort> onSort;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final artists = playlistArtists(tracks);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: pal.border),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 240,
          child: TextField(
            autofocus: true,
            style: Cristal.ui(14, weight: 500, color: pal.text),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: BorderSide(color: pal.accent),
              ),
              prefixIcon: Icon(Icons.search, size: 16, color: pal.text3),
              hintText: 'Buscar título o artista',
              hintStyle: Cristal.ui(14, weight: 500, color: pal.text3),
            ),
            onChanged: onQuery,
          ),
        ),
        if (artists.length > 1)
          PopupMenuButton<String>(
            tooltip: 'Filtrar por artista',
            onSelected: (v) => onArtist(v.isEmpty ? null : v),
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('Todos')),
              for (final a in artists) PopupMenuItem(value: a, child: Text(a)),
            ],
            child: IgnorePointer(
              child: ModernChip(
                label: artist ?? 'Todos los artistas',
                icon: Icons.person_outline,
                selected: artist != null,
                onTap: () {},
              ),
            ),
          ),
        PopupMenuButton<PlaylistSort>(
          tooltip: 'Ordenar',
          initialValue: sort,
          onSelected: onSort,
          itemBuilder: (_) => [
            for (final s in PlaylistSort.values)
              PopupMenuItem(value: s, child: Text(s.label)),
          ],
          child: IgnorePointer(
            child: ModernChip(
              label: sort.label,
              icon: Icons.swap_vert,
              onTap: () {},
            ),
          ),
        ),
        ModernChip(
          label: 'Cerrar búsqueda y orden',
          icon: Icons.close,
          width: ModernChip.height,
          onTap: onClose,
        ),
      ],
    );
  }
}
