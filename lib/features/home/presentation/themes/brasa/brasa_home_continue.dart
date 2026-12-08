import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';
import 'package:aurora_music/features/home/presentation/themes/brasa/brasa_home_widgets.dart';
import 'package:aurora_music/features/home/presentation/home_theme.dart';

/// Mobile header: ember logo, "Aurora" and settings (>=48). No cast button:
/// the app does not stream to devices.
class BrasaMobileHeader extends StatelessWidget {
  const BrasaMobileHeader({
    super.key,
    required this.pad,
    required this.onSettings,
  });
  final double pad;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(pad, 4, pad - 8, 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              gradient: const RadialGradient(
                center: Alignment(0, .4),
                colors: [Color(0xffffb04a), Brasa.ember, Color(0xffb3401f)],
                stops: [0, .45, 1],
              ),
              boxShadow: [
                BoxShadow(
                  color: Brasa.ember.withValues(alpha: .5),
                  blurRadius: 12,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Aurora',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Brasa.serif(20, wght: 700, tracking: -.01),
            ),
          ),
          if (onSettings != null)
            IconButton(
              tooltip: 'Ajustes',
              color: Brasa.cloud,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
        ],
      ),
    ),
  );
}

/// Empty library: an invitation to start.
class BrasaHomeWelcome extends StatelessWidget {
  const BrasaHomeWelcome({super.key, required this.d});
  final HomePageData d;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: Brasa.graphite,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tu historia empieza aquí', style: Brasa.serif(22)),
        const SizedBox(height: 8),
        Text(
          'Busca una canción o abre tus archivos para comenzar.',
          style: Brasa.sans(14, color: Brasa.cloud),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Brasa.ember,
                foregroundColor: Brasa.onEmber,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: d.onSearch,
              icon: const Icon(Icons.search),
              label: const Text('Encontrar música'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Brasa.cream,
                minimumSize: const Size(0, 48),
                side: BorderSide.none,
                backgroundColor: Brasa.ash,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: d.controller.importFiles,
              icon: const Icon(Icons.add),
              label: const Text('Añadir música a tu biblioteca'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// "Keep listening": hero + compact rows (desktop) or tiles (mobile).
class BrasaContinue extends StatelessWidget {
  const BrasaContinue({
    super.key,
    required this.d,
    required this.tracks,
    required this.inner,
    required this.mobile,
    required this.filtered,
  });
  final HomePageData d;
  final List<Track> tracks;
  final double inner;
  final bool mobile, filtered;

  Widget _track(
    BuildContext context,
    Track t,
    Widget Function(BuildContext context, VoidCallback onPlay, bool playing) b,
  ) => TrackActionsRegion(
    controller: d.controller,
    track: t,
    builder: (context, _) => b(
      context,
      () => d.play(context, t, tracks),
      d.controller.currentTrack?.id == t.id,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final header = BrasaSectionHeader('Seguir escuchando', mobile: mobile);
    if (tracks.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          Text(
            filtered
                ? 'No hay pistas que cumplan este filtro.'
                : 'Aún no has escuchado nada.',
            style: Brasa.sans(14, color: Brasa.cloud),
          ),
        ],
      );
    }
    Widget hero(Track t) => _track(
      context,
      t,
      (context, onPlay, playing) =>
          BrasaContinueHero(track: t, playing: playing, onPlay: onPlay),
    );
    Widget row(Track t) => _track(
      context,
      t,
      (context, onPlay, playing) =>
          BrasaContinueRow(track: t, playing: playing, onPlay: onPlay),
    );
    Widget tile(Track t) => _track(
      context,
      t,
      (context, onPlay, playing) =>
          BrasaContinueTile(track: t, playing: playing, onPlay: onPlay),
    );
    Widget pairs(List<Widget> items, int cols) => Column(
      children: [
        for (var i = 0; i < items.length; i += cols) ...[
          if (i > 0) SizedBox(height: mobile ? 8 : 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var j = i; j < i + cols; j++) ...[
                if (j > i) SizedBox(width: mobile ? 8 : 12),
                Expanded(child: j < items.length ? items[j] : const SizedBox()),
              ],
            ],
          ),
        ],
      ],
    );

    final Widget body;
    if (mobile || inner < 520) {
      final cols = inner >= 340 && scale <= 1.3 ? 2 : 1;
      body = pairs([for (final t in tracks.take(4)) tile(t)], cols);
    } else {
      final rest = tracks.skip(1).take(4).toList();
      final rows = [for (final t in rest) row(t)];
      if (inner >= 700 && scale <= 1.4) {
        body = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 135, child: hero(tracks.first)),
            const SizedBox(width: 12),
            Expanded(
              flex: 200,
              child: rows.isEmpty ? const SizedBox() : pairs(rows, 2),
            ),
          ],
        );
      } else {
        body = Column(
          children: [
            hero(tracks.first),
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 12),
              pairs(rows, inner >= 560 && scale <= 1.4 ? 2 : 1),
            ],
          ],
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [header, body],
    );
  }
}

/// Hero card: dimmed cover in the background, caption, title and play
/// squircle.
class BrasaContinueHero extends StatelessWidget {
  const BrasaContinueHero({
    super.key,
    required this.track,
    required this.playing,
    required this.onPlay,
  });
  final Track track;
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final detail = [
      track.artist,
      if (track.album?.trim().isNotEmpty == true) track.album!.trim(),
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    return RepaintBoundary(
      child: Material(
        color: Brasa.graphite,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPlay,
          child: Stack(
            children: [
              Positioned.fill(child: BrasaFill(track: track, px: 360)),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Brasa.graphite.withValues(alpha: .65),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x8C0F0A08), Color(0xF00F0A08)],
                      stops: [.1, 1],
                    ),
                  ),
                ),
              ),
              Container(
                constraints: const BoxConstraints(minHeight: 168),
                alignment: Alignment.bottomLeft,
                padding: const EdgeInsets.fromLTRB(20, 20, 88, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const BrasaCaption(
                      'Continúa donde lo dejaste',
                      dot: true,
                      color: Brasa.cloud,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      track.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Brasa.serif(
                        26,
                        color: playing ? Brasa.ember : Brasa.cream,
                      ),
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Brasa.sans(14, color: Brasa.cloud),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                right: 20,
                bottom: 20,
                child: BrasaPlayButton(
                  onPressed: onPlay,
                  tooltip: track.isPendingSpotifyMatch
                      ? 'Elegir audio para ${track.title}'
                      : 'Reproducir ${track.title}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact desktop row: 56 cover, title, artist and mono time.
class BrasaContinueRow extends StatelessWidget {
  const BrasaContinueRow({
    super.key,
    required this.track,
    required this.playing,
    required this.onPlay,
  });
  final Track track;
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final time = brasaClock(track.duration);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Semantics(
      button: true,
      label: 'Reproducir ${track.title}',
      excludeSemantics: true,
      onTap: onPlay,
      child: Material(
        color: Brasa.graphite,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: Brasa.ash,
          onTap: onPlay,
          child: LayoutBuilder(
            builder: (context, box) => ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 78),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      child: BrasaCover(track: track, radius: 10, px: 112),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            track.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Brasa.sans(
                              14,
                              color: playing ? Brasa.ember : Brasa.cream,
                              weight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Brasa.sans(
                              12,
                              color: Brasa.cloud,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (time.isNotEmpty && box.maxWidth >= 230 && scale <= 1.3)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, right: 8),
                        child: Text(time, style: Brasa.mono(11, tracking: .04)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact mobile tile: full-bleed 56 cover + title (up to 2 lines).
class BrasaContinueTile extends StatelessWidget {
  const BrasaContinueTile({
    super.key,
    required this.track,
    required this.playing,
    required this.onPlay,
  });
  final Track track;
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Reproducir ${track.title}',
    excludeSemantics: true,
    onTap: onPlay,
    child: Material(
      color: Brasa.graphite,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPlay,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: BrasaFill(track: track, px: 112),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    track.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Brasa.sans(
                      13,
                      color: playing ? Brasa.ember : Brasa.cream,
                      weight: FontWeight.w500,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    ),
  );
}
