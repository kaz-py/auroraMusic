import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:aurora_music/features/home/presentation/greeting_art.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/atelier_theme.dart';
import 'package:aurora_music/shared/widgets/atelier_widgets.dart';
import 'package:aurora_music/shared/widgets/home_introduction.dart'
    show studioClock;
import 'package:aurora_music/features/home/presentation/home_theme.dart';

String _salute(DateTime now) => now.hour < 6
    ? 'Buenas noches'
    : now.hour < 13
    ? 'Buenos días'
    : now.hour < 21
    ? 'Buenas tardes'
    : 'Buenas noches';

/// Large greeting: "Buenas tardes, *Pablo*." and a line with the real library
/// summary.
class AtelierGreeting extends StatelessWidget {
  const AtelierGreeting({
    super.key,
    required this.controller,
    required this.desktop,
  });
  final AppController controller;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final t = AtelierTokens.of(context);
    final now = studioClock();
    final name = controller.profileName.trim();
    final size = desktop ? 56.0 : 38.0;
    final summary =
        '${controller.tracks.length} canciones · ${controller.playlists.length} listas en tu biblioteca';
    return GreetingArt(
      asset: 'assets/theme_art/atelier.png',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (desktop) Text(atelierDateLabel(now), style: t.mono(size: 11)),
          if (desktop) const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: _salute(now)),
                if (name.isNotEmpty) ...[
                  const TextSpan(text: ', '),
                  TextSpan(
                    text: name,
                    style: t.serif(
                      size,
                      italic: true,
                      color: t.accentText,
                      height: 1.05,
                      letterSpacing: desktop ? -1.1 : -.4,
                    ),
                  ),
                ],
                const TextSpan(text: '.'),
              ],
            ),
            style: t.serif(
              size,
              height: 1.05,
              letterSpacing: desktop ? -1.1 : -.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            summary,
            style: t.serif(desktop ? 20 : 17, italic: true, color: t.ink2),
          ),
        ],
      ),
    );
  }
}

/// Numbered header + content.
class AtelierSection extends StatelessWidget {
  const AtelierSection({
    super.key,
    required this.number,
    required this.title,
    required this.child,
    this.trailing,
    this.subtitle,
  });
  final int number;
  final String title;
  final String? trailing;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = AtelierTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AtelierSectionHead(number: number, title: title, trailing: trailing),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!, style: t.ui(13, color: t.ink2)),
        ],
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}

class AtelierEmptyHero extends StatelessWidget {
  const AtelierEmptyHero({super.key, required this.data});
  final HomePageData data;

  @override
  Widget build(BuildContext context) {
    final t = AtelierTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tu historia empieza aquí', style: t.serif(32)),
        const SizedBox(height: 8),
        Text(
          'Busca una canción o abre tus archivos para comenzar.',
          style: t.ui(14, color: t.ink2),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: data.onSearch,
          icon: const Icon(Icons.search),
          label: const Text('Encontrar música'),
        ),
      ],
    );
  }
}

class AtelierHero extends StatelessWidget {
  const AtelierHero({super.key, required this.data, required this.track});
  final HomePageData data;
  final Track track;

  @override
  Widget build(BuildContext context) {
    final t = AtelierTokens.of(context);
    final c = data.controller;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return ListenableBuilder(
      listenable: c.audio,
      builder: (context, _) {
        final current = c.nowTrack?.id == track.id;
        final duration = current && c.audio.duration > Duration.zero
            ? c.audio.duration
            : track.duration;
        final position = current ? c.audio.position : Duration.zero;
        final progress = duration > Duration.zero
            ? position.inMilliseconds / duration.inMilliseconds
            : 0.0;
        final playing = current && c.audio.isPlaying;
        final format = atelierFormat(track);
        final album = track.album?.trim();
        final info = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (album != null && album.isNotEmpty)
              Text(
                'ÁLBUM · ${album.toUpperCase()}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.mono(size: 11),
              ),
            const SizedBox(height: 6),
            Text(
              track.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: t.serif(38, height: 1.08, letterSpacing: -.5),
            ),
            const SizedBox(height: 4),
            Text(
              track.artist,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.serif(18, italic: true, color: t.ink2),
            ),
            const SizedBox(height: 16),
            if (duration > Duration.zero) ...[
              Text(
                current
                    ? '-${atelierClock(duration - position)} RESTANTES'
                    : atelierClock(duration),
                style: t.mono(size: 11),
              ),
              AtelierLine(
                progress: progress,
                onSeek: current
                    ? (f) => c.seek(
                        Duration(
                          milliseconds: (duration.inMilliseconds * f).round(),
                        ),
                      )
                    : null,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: c.jamPlaybackActive
                      ? null
                      : () => current
                            ? c.togglePlayback()
                            : data.play(
                                context,
                                track,
                                c.recentTracks.isNotEmpty
                                    ? c.recentTracks
                                    : c.tracks,
                              ),
                  icon: Icon(
                    playing ? Icons.pause : Icons.play_arrow,
                    size: 20,
                  ),
                  label: Text(playing ? 'Pausar' : 'Reanudar'),
                ),
                OutlinedButton.icon(
                  onPressed: c.jamPlaybackActive
                      ? null
                      : () => c.addToQueue(track),
                  icon: const Icon(Icons.playlist_add, size: 20),
                  label: const Text('Añadir a la cola'),
                ),
                if (format != null) AtelierFormatChip(format),
              ],
            ),
          ],
        );
        return LayoutBuilder(
          builder: (context, box) {
            final row = box.maxWidth >= 340 && scale <= 1.3;
            final cover = row
                ? (box.maxWidth * (box.maxWidth > 560 ? .42 : .46)).clamp(
                    120.0,
                    300.0,
                  )
                : math.min(box.maxWidth, 320.0);
            final art = AtelierCover(track: track, size: cover);
            return row
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      art,
                      SizedBox(width: box.maxWidth > 560 ? 24 : 16),
                      Expanded(child: info),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [art, const SizedBox(height: 16), info],
                  );
          },
        );
      },
    );
  }
}

class AtelierDjRow extends StatelessWidget {
  const AtelierDjRow({
    super.key,
    required this.number,
    required this.track,
    required this.meta,
    required this.onTap,
  });
  final int number;
  final Track track;
  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AtelierTokens.of(context);
    return Semantics(
      button: true,
      label: 'Reproducir ${track.title}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.rule)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: Text(
                  number.toString().padLeft(2, '0'),
                  style: t.mono(size: 11, color: t.accentText),
                ),
              ),
              AtelierCover(track: track, size: 48, shadow: false),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.serif(18),
                    ),
                    Text(
                      '${track.artist} · $meta',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.ui(12.5, color: t.ink2),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_arrow, size: 18, color: t.ink2),
            ],
          ),
        ),
      ),
    );
  }
}
