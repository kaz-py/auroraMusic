/// «Recomendaciones» and «Últimos lanzamientos» of the Modern home.
/// Presentation only: data and retries belong to [HomeRecommendations] and
/// [FollowService]. Owner: Modern theme.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/home_recommendations.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';
import 'package:aurora_music/features/home/presentation/themes/modern/modern_home_widgets.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

class ModernHomeRecommendations extends StatefulWidget {
  const ModernHomeRecommendations({
    super.key,
    required this.data,
    required this.suggestions,
  });

  final HomePageData data;
  final HomeRecommendations suggestions;

  @override
  State<ModernHomeRecommendations> createState() =>
      _ModernHomeRecommendationsState();
}

class _ModernHomeRecommendationsState extends State<ModernHomeRecommendations> {
  @override
  void initState() {
    super.initState();
    // After the first frame: opening Home never waits for the network. The
    // service decides whether its last result is still good.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.suggestions.ensureFresh());
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.suggestions,
    builder: (context, _) {
      final data = widget.data;
      final service = widget.suggestions;
      final tracks = service.items;
      final loading = service.loading || !service.attempted;
      void retry() => unawaited(service.refresh());
      return _Section(
        key: const ValueKey('home-recommendations'),
        title: 'Recomendaciones',
        onRefresh: tracks.isEmpty ? null : retry,
        refreshing: service.loading,
        status: service.failed
            ? _Status(
                'No se pudo consultar YouTube. Revisa tu conexión.',
                onRetry: retry,
              )
            : tracks.isNotEmpty
            ? null
            : loading
            ? const _Status('Buscando recomendaciones…', busy: true)
            : const _Status(
                'Marca canciones con Me gusta o escucha algo y aquí '
                'aparecerán recomendaciones.',
              ),
        count: tracks.length,
        tile: (context, i, side) {
          final track = tracks[i];
          void play() =>
              unawaited(data.play(context, track, tracks, replaceQueue: false));
          return TrackActionsRegion(
            controller: data.controller,
            track: track,
            builder: (context, _) => ModernHomeSquareTile(
              side: side,
              title: track.title,
              meta: track.artist,
              tooltip: 'Reproducir ${track.title}',
              onTap: play,
              cover: Artwork(track: track, size: side, radius: 16),
            ),
          );
        },
      );
    },
  );
}

class ModernHomeReleases extends StatelessWidget {
  const ModernHomeReleases({
    super.key,
    required this.data,
    required this.follow,
  });

  final HomePageData data;
  final FollowService follow;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: follow,
    builder: (context, _) {
      final news = follow.news;
      void retry() => unawaited(follow.retry().catchError((Object _) {}));
      final _Status? status;
      if (news.isNotEmpty) {
        status = null;
      } else if (follow.loadFailed) {
        status = _Status(
          'No se pudieron leer tus artistas seguidos.',
          onRetry: retry,
        );
      } else if (!follow.loaded) {
        status = const _Status('Cargando novedades…', busy: true);
      } else if (follow.artists.isEmpty) {
        status = const _Status(
          'Aún no sigues a ningún artista. Síguelos desde su ficha o desde el '
          'reproductor y verás aquí sus lanzamientos.',
        );
      } else if (follow.checking) {
        status = const _Status('Buscando novedades…', busy: true);
      } else if (follow.checkFailed) {
        status = _Status(
          'No se pudieron buscar novedades. Revisa tu conexión.',
          onRetry: retry,
        );
      } else {
        status = const _Status(
          'Sin lanzamientos nuevos por ahora. Aparecerán aquí cuando tus '
          'artistas publiquen algo.',
        );
      }
      return _Section(
        key: const ValueKey('home-releases'),
        title: 'Últimos lanzamientos',
        status: status,
        count: news.length,
        tile: (context, i, side) {
          final release = news[i];
          return ModernHomeSquareTile(
            key: ValueKey('home-release-${release.id}'),
            side: side,
            title: release.title,
            meta: release.artistName,
            tooltip: 'Abrir ${release.title}',
            onTap: () => data.onOpenEntry?.call(release.entry),
            cover: Artwork(
              track: Track(
                id: 'release:${release.id}',
                title: release.title,
                artist: release.artistName,
                artworkUrl: release.artworkUrl,
              ),
              size: side,
              radius: 16,
            ),
          );
        },
      );
    },
  );
}

/// What a section says instead of (or besides) its cards.
class _Status {
  const _Status(this.message, {this.busy = false, this.onRetry});

  final String message;
  final bool busy;
  final VoidCallback? onRetry;
}

/// Title, optional status line and a grid of square cards: seven per row on
/// wide screens like «Tus listas», two on phones.
class _Section extends StatefulWidget {
  const _Section({
    super.key,
    required this.title,
    required this.status,
    required this.count,
    required this.tile,
    this.onRefresh,
    this.refreshing = false,
  });

  final String title;
  final VoidCallback? onRefresh;
  final bool refreshing;
  final _Status? status;
  final int count;
  final Widget Function(BuildContext context, int index, double side) tile;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  static const _wideColumns = 7;
  static const _wideRows = 2;
  static const _phoneColumns = 2;
  static const _phoneRows = 3;
  static const _phoneBreakpoint = 600.0;

  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final cr = Cristal.of(context);
    final status = widget.status;
    return LayoutBuilder(
      builder: (context, box) {
        final phone = box.maxWidth < _phoneBreakpoint;
        final columns = phone ? _phoneColumns : _wideColumns;
        final limit = columns * (phone ? _phoneRows : _wideRows);
        final gap = phone ? 12.0 : 20.0;
        final side = (box.maxWidth - gap * (columns - 1)) / columns;
        final shown = _all ? widget.count : math.min(limit, widget.count);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModernHomeSection(title: widget.title, trailing: _refresh(phone)),
            const SizedBox(height: 14),
            if (status != null)
              Padding(
                padding: EdgeInsets.only(bottom: shown > 0 ? 12 : 0),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (status.busy)
                      SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: cr.accent,
                        ),
                      ),
                    Text(
                      status.message,
                      style: Cristal.ui(14, weight: 500, color: cr.text2),
                    ),
                    if (status.onRetry != null)
                      ModernHomePill(
                        label: 'Reintentar',
                        onTap: status.onRetry,
                      ),
                  ],
                ),
              ),
            if (shown > 0)
              Wrap(
                spacing: gap,
                runSpacing: 24,
                children: [
                  for (var i = 0; i < shown; i++) widget.tile(context, i, side),
                ],
              ),
            // Below the cards: beside the title it would not fit on phones.
            if (widget.count > limit) ...[
              const SizedBox(height: 8),
              ModernHomePill(
                link: true,
                label: _all ? 'Ver menos' : 'Ver todo',
                onTap: () => setState(() => _all = !_all),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Icon only on phones, so the title keeps its line.
  Widget? _refresh(bool phone) {
    final onRefresh = widget.onRefresh;
    if (onRefresh == null) return null;
    final onTap = widget.refreshing ? null : onRefresh;
    return phone
        ? IconButton(
            tooltip: 'Actualizar',
            color: Cristal.of(context).text,
            icon: const Icon(Icons.refresh),
            onPressed: onTap,
          )
        : ModernHomePill(
            icon: Icons.refresh,
            label: 'Actualizar',
            busy: widget.refreshing,
            onTap: onTap,
          );
  }
}
