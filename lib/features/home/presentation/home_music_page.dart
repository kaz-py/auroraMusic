import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/dj/application/home_recommendations.dart';
import 'package:aurora_music/features/library/domain/follow_models.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';

/// Inicio. Conserva el estado y la lógica compartida; la maquetación de cada
/// tema vive en `ui/home/home_<tema>.dart` (ver [HomeTheme]).
class HomeMusicPage extends StatelessWidget {
  const HomeMusicPage({
    super.key,
    required this.controller,
    required this.onSearch,
    required this.onDownloads,
    required this.onLikes,
    required this.onOpenPlaylist,
    this.onVinyl,
    this.onSearchQuery,
    this.onSettings,
    this.onLibrary,
    this.onDjPage,
    this.onProfile,
    this.follow,
    this.suggestions,
    this.onOpenEntry,
  });
  final AppController controller;
  final VoidCallback onSearch, onDownloads, onLikes;
  final ValueChanged<MusicPlaylist> onOpenPlaylist;
  final VoidCallback? onVinyl;
  final ValueChanged<String>? onSearchQuery;
  final VoidCallback? onSettings, onLibrary, onDjPage, onProfile;
  final FollowService? follow;
  final HomeRecommendations? suggestions;
  final ValueChanged<SearchEntry>? onOpenEntry;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, follow]),
    builder: (context, _) {
      final c = controller;
      final recommendations = c.recommendations;
      final recommendedTracks = recommendations.map((r) => r.track).toList();
      final libraryIds = c.tracks.map((t) => t.id).toSet();
      final personalized =
          c.favoriteIds.any(libraryIds.contains) ||
          c.playlists.any((p) => p.trackIds.any(libraryIds.contains)) ||
          c.recentTracks.isNotEmpty;
      // Solo los artistas que el usuario sigue (no los deducidos de la biblioteca).
      final followed = follow?.artists ?? const <FollowedArtist>[];
      return homeThemeOf(context).buildPage(
        context,
        HomePageData(
          controller: c,
          onSearch: onSearch,
          onDownloads: onDownloads,
          onLikes: onLikes,
          onOpenPlaylist: onOpenPlaylist,
          onVinyl: onVinyl,
          onSearchQuery: onSearchQuery,
          onSettings: onSettings,
          onLibrary: onLibrary,
          onDjPage: onDjPage,
          onProfile: onProfile,
          recommendations: recommendations,
          recommendedTracks: recommendedTracks,
          personalized: personalized,
          followed: followed,
          suggestions: suggestions,
          follow: follow,
          onOpenEntry: onOpenEntry,
        ),
      );
    },
  );
}
