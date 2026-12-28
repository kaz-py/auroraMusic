import 'package:flutter/material.dart';

import 'package:aurora_music/features/library/application/artist_overview.dart';
import 'package:aurora_music/features/library/presentation/artists_page_data.dart';
import 'package:aurora_music/features/library/presentation/artists_tiles.dart';
import 'package:aurora_music/features/library/presentation/themes/modern/modern_artists_hero.dart';
import 'package:aurora_music/features/library/presentation/themes/modern/modern_artists_strip.dart';
import 'package:aurora_music/features/library/presentation/themes/modern/modern_artists_tracks.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

const _sectionGap = 26.0;

/// Content width from which the tracks and the albums sit side by side.
const _twoColumns = 780.0;

/// Followed artists on top and, below, the selected one: header, the songs the
/// user listens to most and the albums of the library.
class ModernArtistsPage extends StatefulWidget {
  const ModernArtistsPage({super.key, required this.data});

  final ArtistsPageData data;

  @override
  State<ModernArtistsPage> createState() => _ModernArtistsPageState();
}

class _ModernArtistsPageState extends State<ModernArtistsPage> {
  String? _selected;

  ArtistsPageData get _data => widget.data;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([?_data.follow, ?_data.controller]),
    builder: (context, _) => SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, box) {
          final padding = modernPagePadding(box.maxWidth);
          final width = box.maxWidth - padding.horizontal;
          final artists = artistEntries(_data.tracks, _data.follow);
          if (artists.isEmpty) {
            return ListView(padding: padding, children: [_empty(context)]);
          }
          final artist = _current(artists);
          // The library of the controller is the live one.
          final library = _data.controller?.tracks ?? _data.tracks;
          final tracks = artistTracks(artist.name, library);
          return ListView(
            padding: padding,
            children: [
              ModernArtistsStrip(
                title: _data.follow != null ? 'Siguiendo' : 'Artistas',
                artists: artists,
                selected: artist.key,
                onSelect: (key) => setState(() => _selected = key),
                onSearch: () => _data.onSearch(''),
              ),
              const SizedBox(height: _sectionGap),
              ModernArtistHero(
                artist: artist,
                tracks: tracks,
                controller: _data.controller,
                follow: _data.follow,
                onPlay: _data.onPlay,
              ),
              const SizedBox(height: _sectionGap),
              ModernArtistDiscography(
                key: ValueKey('artist-${artist.key}'),
                artist: artist.name,
                tracks: tracks,
                controller: _data.controller,
                onPlay: _data.onPlay,
                wide: width >= _twoColumns,
              ),
            ],
          );
        },
      ),
    ),
  );

  /// The chosen artist; by default the one playing now, else the first.
  ArtistEntry _current(List<ArtistEntry> artists) {
    final playing = _data.controller?.nowTrack?.artist.trim().toLowerCase();
    return artists.where((a) => a.key == _selected).firstOrNull ??
        artists.where((a) => a.key == playing).firstOrNull ??
        artists.first;
  }

  Widget _empty(BuildContext context) {
    final c = Cristal.of(context);
    final followed = _data.follow != null;
    return ModernPanel(
      radius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        children: [
          Icon(Icons.mic_none_rounded, size: 40, color: c.accent),
          const SizedBox(height: 16),
          Text(
            followed
                ? 'Aún no sigues a ningún artista'
                : 'Todavía no hay artistas',
            textAlign: TextAlign.center,
            style: Cristal.ui(22, weight: 800, color: c.text),
          ),
          const SizedBox(height: 8),
          Text(
            followed
                ? 'Sigue a un artista desde su perfil o desde el reproductor '
                      'con el botón Seguir.'
                : 'Busca música para encontrar artistas y añadir canciones a '
                      'tu biblioteca.',
            textAlign: TextAlign.center,
            style: Cristal.ui(14, weight: 500, color: c.text2, height: 1.4),
          ),
          const SizedBox(height: 20),
          ModernOutlineButton(
            label: 'Buscar música',
            icon: Icons.search,
            primary: true,
            onPressed: () => _data.onSearch(''),
          ),
        ],
      ),
    );
  }
}
