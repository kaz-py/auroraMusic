import 'package:flutter/material.dart';

import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';

const _kindLabels = <(SearchKind, String)>[
  (SearchKind.songs, 'Canciones'),
  (SearchKind.albums, 'Álbumes'),
  (SearchKind.artists, 'Artistas'),
  (SearchKind.videos, 'Vídeos'),
];

/// Maximum number of recent searches shown as chips.
const _maxRecentChips = 5;

/// Search field, result-type chips and recent searches of the Modern page.
class ModernSearchHeader extends StatelessWidget {
  const ModernSearchHeader({super.key, required this.data});

  final SearchPageData data;

  @override
  Widget build(BuildContext context) {
    final c = data.controller;
    final pal = Cristal.of(context);
    final recent = c.recentSearches.take(_maxRecentChips).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SearchField(data: data),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (kind, label) in _kindLabels)
              ModernChip(
                label: label,
                selected: c.searchKind == kind,
                onTap: () => c.setSearchKind(kind),
              ),
            Container(
              width: 1,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: pal.border,
            ),
            if (recent.isNotEmpty) ...[
              Text(
                'Recientes',
                style: Cristal.ui(13, weight: 500, color: pal.text2),
              ),
              for (final query in recent)
                ModernChip(
                  label: query,
                  onTap: () {
                    data.searchController.text = query;
                    data.searchFocus.unfocus();
                    data.onSubmit(query);
                  },
                ),
              ModernChip(
                label: 'Borrar recientes',
                icon: Icons.delete_outline,
                width: ModernChip.height,
                onTap: c.clearRecentSearches,
              ),
            ],
            ModernChip(
              label: 'Metadatos · Spotify',
              icon: Icons.library_music_outlined,
              onTap: () => data.onSpotifySearchChanged(true),
            ),
            ModernChip(
              label: 'Importar lista',
              icon: Icons.playlist_add,
              onTap: data.onImportPlaylist,
            ),
          ],
        ),
        if (c.searching)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.data});

  final SearchPageData data;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Container(
      height: 68,
      padding: const EdgeInsets.only(left: 22, right: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pal.border),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 24, color: pal.text2),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: data.searchController,
              focusNode: data.searchFocus,
              textInputAction: TextInputAction.search,
              cursorColor: pal.accent,
              style: Cristal.ui(24, weight: 700, color: pal.text, height: 1.2),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'Canción, artista o enlace',
                hintStyle: Cristal.ui(24, weight: 700, color: pal.text3),
              ),
              onSubmitted: data.onSubmit,
              onChanged: (_) => data.onSearchChanged(),
            ),
          ),
          if (wide)
            Text(
              'También pegás enlaces de YouTube o Spotify',
              style: Cristal.ui(13, weight: 500, color: pal.text2),
            ),
          IconButton(
            tooltip: 'Borrar búsqueda',
            icon: Icon(Icons.close, size: 18, color: pal.text2),
            onPressed: () {
              data.searchController.clear();
              data.onSearchChanged();
            },
          ),
        ],
      ),
    );
  }
}
