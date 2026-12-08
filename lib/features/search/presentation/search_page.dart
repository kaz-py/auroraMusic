import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/follow_widgets.dart';
import 'package:aurora_music/features/jam/presentation/spotify_auto_add.dart';
import 'package:aurora_music/features/import/presentation/spotify_browser_panel.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';
import 'package:aurora_music/shared/widgets/shell_chip.dart';
import 'package:aurora_music/shared/widgets/shell_empty_state.dart';
import 'package:aurora_music/shared/widgets/shell_page_layout.dart';
import 'package:aurora_music/shared/widgets/shell_track_tile.dart';

/// Search section: source tabs (YouTube audio / Spotify metadata), the audio
/// search pages (recent searches, results and detail) and the Spotify browser.
class ShellSearchPage extends StatelessWidget {
  const ShellSearchPage({
    super.key,
    required this.controller,
    required this.searchController,
    required this.searchFocus,
    required this.spotifySearch,
    required this.onSpotifySearchChanged,
    required this.onSearchChanged,
    required this.onSubmit,
    required this.spotifyAdder,
    required this.onImportPlaylist,
    required this.followService,
    required this.onSelectMatch,
  });

  final AppController controller;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final bool spotifySearch;
  final ValueChanged<bool> onSpotifySearchChanged;
  final VoidCallback onSearchChanged;
  final ValueChanged<String> onSubmit;
  final SpotifyAutoAdder spotifyAdder;
  final VoidCallback onImportPlaylist;
  final FollowService followService;
  final ValueChanged<Track> onSelectMatch;

  @override
  Widget build(BuildContext context) {
    final chips = [
      ShellChip(
        label: 'Audio · YouTube',
        selected: !spotifySearch,
        onTap: () => onSpotifySearchChanged(false),
      ),
      ShellChip(
        label: 'Metadatos · Spotify',
        selected: spotifySearch,
        onTap: () => onSpotifySearchChanged(true),
      ),
    ];
    final column = Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: shellPagePadding(context),
            vertical: 8,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            // Slush: a single line with horizontal scroll (not 3 lines).
            child: isSlush(context)
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(spacing: 8, children: chips),
                  )
                : Wrap(spacing: 8, children: chips),
          ),
        ),
        Expanded(
          child: spotifySearch
              ? SpotifyBrowserPanel(adder: spotifyAdder)
              : _audioSearchPage(context),
        ),
      ],
    );
    return shellScrollIfShort(context, column);
  }

  Widget _audioSearchPage(BuildContext context) {
    final c = controller;
    final pad = shellPagePadding(context);
    return Column(
      children: [
        // Brasa on wide screens: search lives in the top bar.
        if (!(isBrasa(context) && MediaQuery.sizeOf(context).width >= 600))
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
            child: TextField(
              controller: searchController,
              focusNode: searchFocus,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Canción, artista o enlace',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Buscar',
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: () => onSubmit(searchController.text),
                ),
                border: isBrasa(context)
                    ? OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9999),
                        borderSide: BorderSide.none,
                      )
                    : isModern(context)
                    ? null
                    : const OutlineInputBorder(),
              ),
              onSubmitted: onSubmit,
              onChanged: (_) => onSearchChanged(),
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final (kind, label) in const [
                  (SearchKind.songs, 'Canciones'),
                  (SearchKind.albums, 'Álbumes'),
                  (SearchKind.artists, 'Artistas'),
                  (SearchKind.videos, 'Vídeos'),
                ])
                  ShellChip(
                    label: label,
                    selected: c.searchKind == kind,
                    onTap: () => c.setSearchKind(kind),
                  ),
              ],
            ),
          ),
        ),
        if (c.searching) const LinearProgressIndicator(minHeight: 2),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onImportPlaylist,
              icon: const Icon(Icons.playlist_add),
              label: const Text('Importar una lista por enlace'),
            ),
          ),
        ),
        Expanded(
          // ListTile bands paint on the nearest Material: without this clip the
          // Slush list draws over the tabs and the field.
          child: Material(
            type: MaterialType.transparency,
            clipBehavior: Clip.hardEdge,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final hasSidebar = constraints.maxWidth >= 900;
                final results = c.searchDetail != null
                    ? _searchDetail(context, c, c.searchDetail!)
                    : searchFocus.hasFocus &&
                          searchController.text.trim().isEmpty
                    ? _recentSearchList(context, c)
                    : _searchResults(context, c);
                if (!hasSidebar) return results;
                return Row(
                  children: [
                    SizedBox(width: 220, child: _recentSearchList(context, c)),
                    const VerticalDivider(width: 1),
                    Expanded(child: results),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _recentSearchList(BuildContext context, AppController c) {
    final recent = c.recentSearches;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Búsquedas recientes',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (recent.isNotEmpty)
              TextButton(
                onPressed: c.clearRecentSearches,
                child: const Text('Borrar'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (recent.isEmpty)
          Text(
            'Tus búsquedas aparecerán aquí.',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else
          for (final query in recent)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history, size: 18),
              title: Text(query, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                tooltip: 'Quitar de recientes',
                icon: const Icon(Icons.close, size: 16),
                onPressed: () => c.removeRecentSearch(query),
              ),
              onTap: () {
                searchController.text = query;
                searchFocus.unfocus();
                onSubmit(query);
              },
            ),
      ],
    );
  }

  Widget _searchResults(BuildContext context, AppController c) {
    final entries =
        c.searchKind == SearchKind.albums || c.searchKind == SearchKind.artists;
    final count = entries ? c.searchEntries.length : c.searchResults.length;
    if (count == 0) {
      if (c.searchError != null && !c.searching) {
        return Column(
          children: [
            Expanded(
              child: ShellEmptyState(
                icon: Icons.error_outline,
                title: 'No se pudo buscar',
                message: c.searchError!,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: OutlinedButton.icon(
                onPressed: () => c.search(c.searchQuery),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ),
          ],
        );
      }
      final done = c.searchQuery.isNotEmpty && !c.searching;
      return ShellEmptyState(
        icon: Icons.travel_explore,
        title: c.searching
            ? 'Buscando tu próxima canción…'
            : done
            ? 'Sin resultados'
            : 'Encuentra algo que te mueva',
        message: c.searching
            ? 'La búsqueda puede tardar unos segundos.'
            : done
            ? 'Prueba con otro título o artista, o pega un enlace directo.'
            : 'Escribe un título, artista o pega un enlace compatible.',
      );
    }
    final hasFooter = c.hasMoreSearchResults || c.searchError != null;
    // Near the end the next page is requested (the button remains a fallback
    // and a retry after an error).
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical &&
            n.metrics.extentAfter < 600 &&
            c.hasMoreSearchResults &&
            c.searchError == null) {
          // Outside the notification: the UI cannot be notified mid-layout.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => c.loadMoreSearch(),
          );
        }
        return false;
      },
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: count + (hasFooter ? 1 : 0),
        itemBuilder: (_, i) {
          if (i < count) {
            return entries
                ? _entryTile(context, c, c.searchEntries[i])
                : ShellTrackTile(
                    controller: c,
                    track: c.searchResults[i],
                    items: c.searchResults,
                    searchResult: true,
                    onSelectMatch: onSelectMatch,
                  );
          }
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (c.searchError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'No se pudieron cargar más resultados: ${c.searchError}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (c.hasMoreSearchResults)
                  OutlinedButton.icon(
                    onPressed: c.searchLoadingMore ? null : c.loadMoreSearch,
                    icon: const Icon(Icons.expand_more),
                    label: Text(
                      c.searchLoadingMore ? 'Cargando…' : 'Cargar más',
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _entryTile(BuildContext context, AppController c, SearchEntry entry) =>
      ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: Artwork(
          track: Track(
            id: 'entry:${entry.browseId}',
            title: entry.title,
            artist: entry.subtitle,
            artworkUrl: entry.artworkUrl,
          ),
          artworkContext: ArtworkContext.thumbnail,
          radius: entry.kind == SearchKind.artists ? 28 : 8,
        ),
        title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          entry.subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => c.openSearchEntry(entry),
      );

  Widget _searchDetail(
    BuildContext context,
    AppController c,
    SearchEntry entry,
  ) {
    final tracks = c.searchDetailTracks;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Volver a los resultados',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => c.openSearchEntry(null),
            ),
            Expanded(
              child: Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        if (entry.kind == SearchKind.artists)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FollowButton(
              service: followService,
              name: entry.title,
              browseId: entry.browseId,
              imageUrl: entry.artworkUrl,
            ),
          ),
        if (c.searchDetailLoading) const LinearProgressIndicator(minHeight: 2),
        if (tracks.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: () => c.playTrack(tracks.first, context: tracks),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Reproducir todo'),
              ),
              TrackBatchButtons(controller: c, tracks: tracks),
            ],
          ),
      ],
    );
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: tracks.isEmpty ? 2 : tracks.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) return header;
        if (tracks.isNotEmpty) {
          return ShellTrackTile(
            controller: c,
            track: tracks[i - 1],
            items: tracks,
            onSelectMatch: onSelectMatch,
          );
        }
        return SizedBox(
          height: 320,
          child: c.searchDetailLoading
              ? ShellEmptyState(
                  icon: Icons.album_outlined,
                  title: 'Cargando…',
                  message: entry.title,
                )
              : ShellEmptyState(
                  icon: c.searchDetailError != null
                      ? Icons.error_outline
                      : Icons.music_off_outlined,
                  title: c.searchDetailError != null
                      ? 'No se pudo cargar'
                      : 'Sin canciones',
                  message:
                      c.searchDetailError ??
                      'Este resultado no tiene canciones.',
                ),
        );
      },
    );
  }
}
