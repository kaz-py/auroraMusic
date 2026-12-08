/// Owner: Atelier theme ("Paper and ink").
///
/// Owns the home page (HomeMusicPage): editorial greeting, numbered sections
/// (No. 01 Keep listening, No. 02 Your personal DJ, No. 03 Recommendations)
/// and the shelf cards: cover + serif title + artist, without boxes.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/shared/theme/atelier_theme.dart';
import 'package:aurora_music/shared/widgets/home_introduction.dart'
    show StudioHomeIntroduction;
import 'package:aurora_music/features/home/presentation/themes/atelier/home_atelier_cards.dart';
import 'package:aurora_music/features/home/presentation/themes/atelier/home_atelier_sections.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';

/// Atelier ("Paper and ink"): [HomeTheme] implementation.
const HomeTheme atelierHome = AtelierHomeTheme();

class AtelierHomeTheme extends HomeTheme {
  const AtelierHomeTheme();

  @override
  Widget buildPage(BuildContext context, HomePageData d) =>
      _AtelierHome(data: d);

  @override
  Widget introduction(
    BuildContext context,
    StudioHomeIntroduction intro,
    Track? track,
  ) => AtelierGreeting(controller: intro.controller, desktop: true);

  @override
  Widget groupTile(
    BuildContext context, {
    required Track cover,
    required String title,
    required String count,
    required bool artist,
    required String tooltip,
    required VoidCallback onPlay,
  }) => AtelierTile(
    track: cover,
    title: title,
    subtitle: count,
    tooltip: tooltip,
    round: artist,
    onPlay: onPlay,
  );

  @override
  Widget trackTile(
    BuildContext context, {
    required AppController controller,
    required Track track,
    required String actionLabel,
    required VoidCallback onPlay,
    String? reason,
  }) => AtelierTile(
    track: track,
    title: track.title,
    subtitle: track.artist,
    reason: reason,
    tooltip: track.isPendingSpotifyMatch
        ? 'Elegir audio para ${track.title}'
        : '$actionLabel ${track.title}',
    onPlay: onPlay,
  );

  @override
  Widget recentTile(
    BuildContext context, {
    required AppController controller,
    required Track track,
    required String actionLabel,
    required VoidCallback onPlay,
  }) => AtelierTile(
    track: track,
    title: track.title,
    subtitle: track.artist,
    tooltip: '$actionLabel ${track.title}',
    onPlay: onPlay,
  );
}

class _AtelierHome extends StatefulWidget {
  const _AtelierHome({required this.data});
  final HomePageData data;

  @override
  State<_AtelierHome> createState() => _AtelierHomeState();
}

class _AtelierHomeState extends State<_AtelierHome> {
  /// Mobile: section filter (0 all, 1 music, 2 DJ, 3 playlists).
  int _filter = 0;

  bool _show(int group) => _filter == 0 || _filter == group;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final c = d.controller;
    return LayoutBuilder(
      builder: (context, box) {
        final desktop = box.maxWidth >= 720;
        final pad = desktop ? 48.0 : 20.0;
        final inner = box.maxWidth - 2 * pad;
        final split = inner >= 900;
        final hero = _hero(context, d);
        final recs = d.recommendations;
        final dj = _djSection(
          context,
          d,
          recs.take(4).toList(),
          mobile: !desktop,
        );
        final forYou = recs.length > 4
            ? recs.skip(4).map((r) => (r.track, r.reason)).toList()
            : [for (final tr in c.tracks.take(6)) (tr, null as String?)];
        var n = 0;
        int next() => ++n;
        final sections = <Widget>[
          if (_show(1) && _show(2) && split)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: hero(next())),
                const SizedBox(width: 48),
                Expanded(flex: 5, child: dj(next())),
              ],
            )
          else ...[
            if (_show(1)) hero(next()),
            if (_show(2)) dj(next()),
          ],
          if (_show(2) && forYou.isNotEmpty)
            AtelierSection(
              number: next(),
              title: 'Recomendaciones para ti',
              trailing: d.personalized ? 'ACTUALIZADO HOY' : null,
              child: AtelierEditorial(
                key: const ValueKey('home-recommendations'),
                data: d,
                items: forYou,
              ),
            ),
          if (_show(1) && c.recentTracks.isNotEmpty)
            AtelierSection(
              number: next(),
              title: 'Escuchados recientemente',
              trailing: 'CONTINÚA DONDE LO DEJASTE',
              child: AtelierShelf(
                key: const ValueKey('home-recent'),
                count: c.recentTracks.length,
                builder: (i) => HomeRecentSleeve(
                  controller: c,
                  track: c.recentTracks[i],
                  actionLabel: 'Reanudar',
                  onPlay: () =>
                      d.play(context, c.recentTracks[i], c.recentTracks),
                ),
              ),
            ),
          if (_show(3) && c.playlists.isNotEmpty)
            AtelierSection(
              number: next(),
              title: 'Tus listas',
              child: AtelierShelf(
                key: const ValueKey('home-playlists'),
                count: c.playlists.length,
                builder: (i) => AtelierPlaylistTile(
                  controller: c,
                  playlist: c.playlists[i],
                  onOpen: d.onOpenPlaylist,
                ),
              ),
            ),
          if (_show(1) && d.followed.isNotEmpty)
            AtelierSection(
              number: next(),
              title: 'Tus artistas',
              child: AtelierShelf(
                key: const ValueKey('home-artists'),
                count: d.followed.length,
                builder: (i) => d.followedCard(d.followed[i]),
              ),
            ),
          if (_show(1) && c.discoveredRecommendations.isNotEmpty)
            AtelierSection(
              number: next(),
              title: 'Encontradas en YouTube',
              trailing: 'BÚSQUEDA SOLICITADA POR TI',
              child: AtelierShelf(
                count: c.discoveredRecommendations.length,
                builder: (i) => HomeTrackCard(
                  controller: c,
                  track: c.discoveredRecommendations[i],
                  actionLabel: 'Reproducir',
                  onPlay: () => d.play(
                    context,
                    c.discoveredRecommendations[i],
                    c.discoveredRecommendations,
                    replaceQueue: false,
                  ),
                ),
              ),
            ),
          if (_show(1) && c.tracks.isNotEmpty)
            AtelierSection(
              number: next(),
              title: 'Tu colección',
              trailing:
                  '${c.tracks.length} CANCIONES · ${c.playlists.length} LISTAS',
              child: AtelierShelf(
                key: const ValueKey('home-library'),
                count: c.tracks.length,
                builder: (i) => HomeTrackCard(
                  controller: c,
                  track: c.tracks[i],
                  actionLabel: 'Escuchar',
                  onPlay: () => d.play(context, c.tracks[i], c.tracks),
                ),
              ),
            ),
        ];
        return ListView(
          padding: EdgeInsets.fromLTRB(pad, desktop ? 8 : 16, pad, 32),
          children: [
            AtelierGreeting(controller: c, desktop: desktop),
            const SizedBox(height: 16),
            if (desktop) _quickLinks(context, d) else _filters(context),
            const SizedBox(height: 24),
            for (final s in sections) ...[s, const SizedBox(height: 32)],
            if (c.tracks.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: c.importFiles,
                  icon: const Icon(Icons.add),
                  label: const Text('Añadir música a tu biblioteca'),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _quickLinks(BuildContext context, HomePageData d) {
    final t = AtelierTokens.of(context);
    Widget link(IconData icon, String label, VoidCallback onTap) =>
        OutlinedButton.icon(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: t.ink,
            side: BorderSide(color: t.rule),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(2),
            ),
            textStyle: t.mono(size: 12),
          ),
          icon: Icon(icon, size: 16),
          label: Text(label),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        link(Icons.download_outlined, 'DESCARGAS LOCALES', d.onDownloads),
        link(Icons.favorite_border, 'FAVORITOS', d.onLikes),
      ],
    );
  }

  Widget _filters(BuildContext context) {
    final t = AtelierTokens.of(context);
    const labels = ['TODO', 'MÚSICA', 'DJ', 'LISTAS'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            button: true,
            selected: _filter == i,
            child: InkWell(
              onTap: () => setState(() => _filter = i),
              child: IntrinsicWidth(
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: 44,
                    minWidth: 44,
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: _filter == i ? t.ink : Colors.transparent,
                    border: Border.all(color: _filter == i ? t.ink : t.rule),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Text(
                    labels[i],
                    style: t.mono(
                      size: 12,
                      color: _filter == i ? t.paper : t.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// No. "Keep listening".
  Widget Function(int) _hero(BuildContext context, HomePageData d) {
    final c = d.controller;
    final track =
        c.nowTrack ?? c.recentTracks.firstOrNull ?? c.tracks.firstOrNull;
    return (n) => AtelierSection(
      number: n,
      title: 'Seguir escuchando',
      trailing: c.recentTracks.isEmpty ? null : 'HISTORIAL',
      child: track == null
          ? AtelierEmptyHero(data: d)
          : AtelierHero(data: d, track: track),
    );
  }

  Widget Function(int) _djSection(
    BuildContext context,
    HomePageData d,
    List<TrackRecommendation> recs, {
    required bool mobile,
  }) {
    final c = d.controller;
    final items = recs;
    return (n) => AtelierSection(
      number: n,
      title: 'Tu DJ personal',
      subtitle: items.isEmpty
          ? null
          : d.personalized
          ? 'Basado en tus favoritos, listas y escucha reciente'
          : 'Aún no hay señales personales; elegimos de tu biblioteca',
      child: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                c.tracks.isEmpty
                    ? 'Añade canciones reproducibles y aparecerán recomendaciones aquí.'
                    : 'No hay recomendaciones disponibles con tus filtros y escucha actual.',
                style: AtelierTokens.of(
                  context,
                ).ui(14, color: AtelierTokens.of(context).ink2),
              ),
            )
          : mobile
          ? AtelierShelf(
              key: const ValueKey('home-dj'),
              count: items.length,
              builder: (i) => AtelierTile(
                track: items[i].track,
                title: items[i].track.title,
                subtitle: items[i].reason,
                tooltip: 'Reproducir ${items[i].track.title}',
                onPlay: () => d.play(
                  context,
                  items[i].track,
                  d.recommendedTracks,
                  replaceQueue: false,
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  AtelierDjRow(
                    number: i + 1,
                    track: items[i].track,
                    meta: items[i].reason,
                    onTap: () => d.play(
                      context,
                      items[i].track,
                      d.recommendedTracks,
                      replaceQueue: false,
                    ),
                  ),
              ],
            ),
    );
  }
}
