import 'package:flutter/material.dart';

import 'package:aurora_music/features/library/presentation/artists_tiles.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

const _avatar = 60.0;
const _itemWidth = 84.0;

/// Width below which the title and the search button leave the avatar row.
const _compact = 620.0;

/// Round avatars of the artists, with the selected one ringed.
class ModernArtistsStrip extends StatelessWidget {
  const ModernArtistsStrip({
    super.key,
    required this.title,
    required this.artists,
    required this.selected,
    required this.onSelect,
    required this.onSearch,
  });

  final String title;
  final List<ArtistEntry> artists;
  final String selected;
  final ValueChanged<String> onSelect;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final heading = Semantics(
      header: true,
      child: Text(title, style: Cristal.ui(16, weight: 800, color: c.text)),
    );
    final search = ModernOutlineButton(
      label: 'Buscar artistas',
      icon: Icons.search,
      radius: 22,
      onPressed: onSearch,
    );
    final avatars = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, artist) in artists.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            _item(context, artist),
          ],
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < _compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: heading),
                    Flexible(flex: 0, child: search),
                  ],
                ),
                const SizedBox(height: 12),
                avatars,
              ],
            )
          : Row(
              children: [
                heading,
                const SizedBox(width: 20),
                Expanded(child: avatars),
                const SizedBox(width: 12),
                search,
              ],
            ),
    );
  }

  Widget _item(BuildContext context, ArtistEntry artist) {
    final c = Cristal.of(context);
    final on = artist.key == selected;
    return Semantics(
      button: true,
      selected: on,
      label: artist.name,
      excludeSemantics: true,
      onTap: () => onSelect(artist.key),
      child: Tooltip(
        message: 'Ver ${artist.name}',
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => onSelect(artist.key),
          child: SizedBox(
            width: _itemWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 2,
                        color: on ? c.accent : Colors.transparent,
                      ),
                    ),
                    child: Artwork(
                      track: artist.cover,
                      artworkContext: ArtworkContext.thumbnailDetail,
                      size: _avatar,
                      radius: _avatar / 2,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      artist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cristal.ui(
                        13,
                        weight: on ? 700 : 600,
                        color: on ? c.text : c.text2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
