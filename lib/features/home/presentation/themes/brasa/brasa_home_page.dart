/// Owner: Brasa theme. Home page ("Room with a stove"): mono date, serif
/// greeting, filters, "Keep listening", DJ band and recommendations.
library;

import 'package:flutter/material.dart';
import 'package:aurora_music/features/home/presentation/greeting_art.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/features/library/presentation/playlist_shelf.dart';
import 'package:aurora_music/shared/widgets/home_introduction.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';
import 'package:aurora_music/features/home/presentation/themes/brasa/brasa_home_continue.dart';
import 'package:aurora_music/features/home/presentation/themes/brasa/brasa_home_dj.dart';
import 'package:aurora_music/features/home/presentation/themes/brasa/brasa_home_widgets.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';

const _weekdays = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// «JUEVES 12 DE NOVIEMBRE · 21:40».
String brasaDateLine(DateTime t) {
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  return '${_weekdays[t.weekday - 1]} ${t.day} de ${_months[t.month - 1]} · $hh:$mm'
      .toUpperCase();
}

/// Saludo según la hora local.
String brasaGreeting(DateTime t) => t.hour < 6 || t.hour >= 20
    ? 'Buenas noches'
    : t.hour < 13
    ? 'Buenos días'
    : 'Buenas tardes';

/// Fecha, saludo y lema. En móvil, lema discreto y sin fecha.
class BrasaGreeting extends StatelessWidget {
  const BrasaGreeting({super.key, required this.name, this.mobile = false});
  final String name;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final now = studioClock();
    final greet = brasaGreeting(now);
    final hello = name.trim().isEmpty ? '$greet.' : '$greet, ${name.trim()}.';
    final size = mobile ? 30.0 : 32.0;
    return GreetingArt(
      asset: 'assets/theme_art/brasa.png',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mobile) ...[
            Text(
              brasaDateLine(now),
              style: Brasa.mono(11, weight: FontWeight.w500),
            ),
            const SizedBox(height: 12),
          ],
          Semantics(
            header: true,
            child: Text(hello, style: Brasa.serif(size, height: 1.08)),
          ),
          if (mobile)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Hay brasas en la estufa.',
                style: Brasa.sans(14, color: Brasa.cloud),
              ),
            )
          else
            Text(
              'Hay brasas en la estufa.',
              style: Brasa.serif(size, color: Brasa.amber, height: 1.08),
            ),
        ],
      ),
    );
  }
}

class BrasaHomePage extends StatefulWidget {
  const BrasaHomePage({super.key, required this.data});
  final HomePageData data;

  @override
  State<BrasaHomePage> createState() => _BrasaHomePageState();
}

class _BrasaHomePageState extends State<BrasaHomePage> {
  BrasaHomeFilter _filter = BrasaHomeFilter.all;

  HomePageData get d => widget.data;

  String _tooltip(Track t, String verb) => t.isPendingSpotifyMatch
      ? 'Elegir audio para ${t.title}'
      : '$verb ${t.title}';

  /// Tarjeta de carril de una pista con sus menús (clic derecho / pulsación larga).
  Widget _card(
    BuildContext context,
    Track t,
    List<Track> list, {
    required double aspect,
    bool replaceQueue = true,
  }) => TrackActionsRegion(
    controller: d.controller,
    track: t,
    builder: (context, _) => BrasaCoverCard(
      cover: t,
      title: t.title,
      subtitle: t.artist,
      aspect: aspect,
      playing: d.controller.currentTrack?.id == t.id,
      tooltip: _tooltip(t, 'Reproducir'),
      onTap: () => d.play(context, t, list, replaceQueue: replaceQueue),
    ),
  );

  Widget _trackShelf(
    BuildContext context, {
    required Key key,
    required String title,
    String? subtitle,
    required List<Track> tracks,
    required List<Track> playList,
    required bool replaceQueue,
    required double pad,
    required double inner,
    required bool mobile,
  }) {
    final itemW = mobile
        ? 132.0
        : ((inner + 16) / 6 - 16).clamp(160.0, 240.0).toDouble();
    final aspect = mobile ? 1.0 : 2.0;
    return BrasaShelf(
      key: key,
      title: title,
      subtitle: subtitle,
      count: tracks.length,
      pad: pad,
      gap: mobile ? 12 : 16,
      itemWidth: itemW,
      itemHeight: BrasaCoverCard.heightFor(context, itemW / aspect),
      itemBuilder: (context, i) => _card(
        context,
        tracks[i],
        playList,
        aspect: aspect,
        replaceQueue: replaceQueue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final c = d.controller;
      final w = box.maxWidth;
      final mobile = MediaQuery.sizeOf(context).width < 600;
      final pad = w >= 600 ? 40.0 : 20.0;
      final inner = w - pad * 2;
      const gap = SizedBox(height: 28);
      Widget padded(Widget child) => Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: child,
      );

      final chips = BrasaFilterChips(
        selected: _filter,
        mobile: mobile,
        alignment: inner >= 760 ? WrapAlignment.end : WrapAlignment.start,
        onChanged: (f) => setState(() => _filter = f),
      );
      final greeting = BrasaGreeting(name: c.profileName, mobile: mobile);

      final recent = (c.recentTracks.isNotEmpty ? c.recentTracks : c.tracks)
          .where((t) => !t.isPendingSpotifyMatch && _filter.accepts(t))
          .toList();
      final recs = [
        for (final r in d.recommendations)
          if (_filter.accepts(r.track)) r.track,
      ];
      final library = c.tracks.where(_filter.accepts).toList();
      final discovered = c.discoveredRecommendations
          .where(_filter.accepts)
          .toList();
      final djCovers = [
        for (final t in [...recs, ...c.tracks])
          if (t.artworkUrl?.isNotEmpty == true) t,
      ];
      final seen = <String>{};
      final covers = [
        for (final t in djCovers)
          if (seen.add(t.artworkUrl!)) t,
      ];

      return ListView(
        padding: EdgeInsets.only(top: mobile ? 0 : 24, bottom: 32),
        children: [
          if (mobile) BrasaMobileHeader(pad: pad, onSettings: d.onSettings),
          padded(
            inner >= 760
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: greeting),
                      const SizedBox(width: 24),
                      Flexible(child: chips),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      greeting,
                      SizedBox(height: mobile ? 12 : 16),
                      chips,
                    ],
                  ),
          ),
          SizedBox(height: mobile ? 16 : 20),
          padded(
            c.tracks.isEmpty
                ? BrasaHomeWelcome(d: d)
                : BrasaContinue(
                    key: const ValueKey('home-recent'),
                    d: d,
                    tracks: recent,
                    inner: inner,
                    mobile: mobile,
                    filtered: _filter != BrasaHomeFilter.all,
                  ),
          ),
          gap,
          padded(
            BrasaDjBand(controller: c, covers: covers, wide: inner >= 520),
          ),
          gap,
          if (recs.isNotEmpty)
            _trackShelf(
              context,
              key: const ValueKey('home-recommendations'),
              title: 'Recomendaciones para ti',
              subtitle: d.personalized
                  ? null
                  : 'Aún no hay señales personales; elegimos de tu biblioteca',
              tracks: recs,
              playList: d.recommendedTracks,
              replaceQueue: false,
              pad: pad,
              inner: inner,
              mobile: mobile,
            )
          else
            padded(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BrasaSectionHeader('Recomendaciones para ti', mobile: mobile),
                  Text(
                    c.tracks.isEmpty
                        ? 'Añade canciones reproducibles y aparecerán recomendaciones aquí.'
                        : 'No hay recomendaciones disponibles con tus filtros y escucha actual.',
                    style: Brasa.sans(14, color: Brasa.cloud),
                  ),
                ],
              ),
            ),
          if (discovered.isNotEmpty) ...[
            gap,
            _trackShelf(
              context,
              key: const ValueKey('home-discovered'),
              title: 'Encontradas en YouTube',
              subtitle: 'Búsqueda solicitada por ti',
              tracks: discovered,
              playList: c.discoveredRecommendations,
              replaceQueue: false,
              pad: pad,
              inner: inner,
              mobile: mobile,
            ),
          ],
          if (c.playlists.isNotEmpty) ...[
            gap,
            padded(
              PlaylistShelf(
                controller: c,
                horizontal: true,
                onOpen: d.onOpenPlaylist,
              ),
            ),
          ],
          if (d.followed.isNotEmpty) ...[
            gap,
            BrasaShelf(
              key: const ValueKey('home-artists'),
              title: 'Tus artistas',
              count: d.followed.length,
              pad: pad,
              gap: 16,
              itemWidth: 132,
              itemHeight: BrasaCoverCard.heightFor(context, 132),
              itemBuilder: (context, i) => d.followedCard(d.followed[i]),
            ),
          ],
          if (library.isNotEmpty) ...[
            gap,
            _trackShelf(
              context,
              key: const ValueKey('home-library'),
              title: 'Tu colección',
              subtitle:
                  '${c.tracks.length} canciones · ${c.playlists.length} listas',
              tracks: library,
              playList: c.tracks,
              replaceQueue: true,
              pad: pad,
              inner: inner,
              mobile: mobile,
            ),
          ],
        ],
      );
    },
  );
}
