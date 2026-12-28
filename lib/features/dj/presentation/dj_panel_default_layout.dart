import 'package:flutter/material.dart';
import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';
import 'package:aurora_music/features/dj/presentation/dj_cold_start.dart';
import 'package:aurora_music/features/dj/presentation/dj_filters_panel.dart';

import 'package:aurora_music/features/dj/presentation/dj_panel_data.dart';
import 'package:aurora_music/features/dj/presentation/dj_session_card.dart';

/// The shared DJ panel layout. Themes that do not draw their own panel
/// build this.
class DjPanelDefaultLayout extends StatelessWidget {
  const DjPanelDefaultLayout({super.key, required this.data});
  final DjPanelData data;
  bool get showRecommendations => data.showRecommendations;
  AppController get controller => data.controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final recommendations = c.djPanelRecommendations;
    void playRecommendation(Track track) {
      if (c.personalDjActive) {
        c.playQueueAt(c.queue.indexOf(track));
      } else {
        c.playTrack(track, replaceQueue: false);
      }
    }

    final filters = c.djFilters;
    final filtered =
        filters.artists.isNotEmpty ||
        filters.trackIds.isNotEmpty ||
        filters.genres.isNotEmpty ||
        filters.excludedArtists.isNotEmpty ||
        filters.excludedTrackIds.isNotEmpty ||
        filters.excludedGenres.isNotEmpty;
    final libraryIds = c.tracks.map((track) => track.id).toSet();
    final personalized =
        c.favoriteIds.any(libraryIds.contains) ||
        c.playlists.any(
          (playlist) => playlist.trackIds.any(libraryIds.contains),
        ) ||
        c.recentTracks.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showRecommendations)
          _sectionTitle(
            context,
            c.personalDjActive ? 'A continuación' : 'Para ti',
            c.personalDjActive
                ? 'Canciones en tu cola'
                : personalized
                ? 'Basado en tus favoritos, listas y escucha reciente'
                : 'Aún no hay señales personales; elegimos de tu biblioteca',
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: c.refreshRecommendations,
              icon: const Icon(Icons.refresh),
              label: const Text('Actualizar recomendaciones'),
            ),
          ],
        ),
        DjSessionCard(controller: c),
        if (c.djNeedsColdStart) DjColdStartCard(controller: c),
        DjFiltersPanel(controller: c),

        if (showRecommendations && recommendations.isEmpty)
          _empty(
            context,
            Icons.auto_awesome_outlined,
            c.personalDjActive
                ? 'No hay canciones en cola'
                : filtered
                ? 'No hay canciones para estos filtros'
                : 'Tu biblioteca está lista para crecer',
            filtered
                ? 'Amplía tu selección o quita los filtros del DJ para encontrar más canciones.'
                : 'Añade canciones reproducibles y aparecerán recomendaciones aquí.',
          )
        else if (showRecommendations)
          ...recommendations.map(
            (recommendation) => TrackActionsRegion(
              controller: c,
              track: recommendation.track,
              builder: (context, hot) => ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Artwork(
                  track: recommendation.track,
                  artworkContext: ArtworkContext.thumbnail,
                  radius: 8,
                ),
                title: Text(
                  recommendation.track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${recommendation.track.artist} · ${recommendation.reason}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => playRecommendation(recommendation.track),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Reproducir ${recommendation.track.title}',
                      onPressed: () => playRecommendation(recommendation.track),
                      icon: const Icon(Icons.play_arrow_rounded),
                    ),
                    TrackMenuButton(
                      controller: c,
                      track: recommendation.track,
                      quickAdd: !c.personalDjActive,
                      quickAddVisible: hot,
                    ),
                  ],
                ),
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed:
                c.discoveringRecommendations || !c.canDiscoverRecommendations
                ? null
                : c.discoverRecommendations,
            icon: c.discoveringRecommendations
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.travel_explore),
            label: Text(
              c.discoveringRecommendations
                  ? 'Buscando en YouTube…'
                  : c.discoveredRecommendations.isEmpty
                  ? 'Descubrir en YouTube'
                  : 'Actualizar descubrimiento',
            ),
          ),
        ),
        if (c.recommendationDiscoveryError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'No se pudo buscar: ${c.recommendationDiscoveryError}',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (showRecommendations && c.discoveredRecommendations.isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionTitle(
            context,
            'Encontradas en YouTube',
            'Búsqueda solicitada por ti',
          ),
          ...c.discoveredRecommendations.map(
            (track) => TrackActionsRegion(
              controller: c,
              track: track,
              builder: (context, hot) => ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Artwork(
                  track: track,
                  artworkContext: ArtworkContext.thumbnail,
                  radius: 8,
                ),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${track.artist} · Resultado de YouTube',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => c.playTrack(track, replaceQueue: false),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Reproducir ${track.title}',
                      onPressed: () => c.playTrack(track, replaceQueue: false),
                      icon: const Icon(Icons.play_arrow_rounded),
                    ),
                    TrackMenuButton(
                      controller: c,
                      track: track,
                      quickAdd: true,
                      quickAddVisible: hot,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title, String subtitle) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );

  Widget _empty(
    BuildContext context,
    IconData icon,
    String title,
    String message,
  ) => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 42,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  height: 1.6,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
