/// Brasa mobile player layout and queue handle.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/song_card.dart';
import 'package:aurora_music/features/shell/presentation/right_panel/brasa_aside.dart';
import 'package:aurora_music/features/playback/presentation/themes/brasa/brasa_player_parts.dart';
import 'package:aurora_music/features/playback/presentation/themes/brasa/player_brasa_shared.dart';
import 'package:aurora_music/features/playback/presentation/player/player_theme.dart';

class BrasaPlayerMobile extends StatelessWidget {
  const BrasaPlayerMobile({
    super.key,
    required this.scope,
    required this.track,
    required this.constraints,
  });
  final PlayerScope scope;
  final Track? track;
  final BoxConstraints constraints;

  void _back() {
    if (scope.onBack != null) {
      scope.onBack!();
    } else {
      scope.onSection?.call(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = scope.controller;
    final side = math.max(
      140.0,
      math.min(
        268.0,
        math.min(constraints.maxWidth - 96, constraints.maxHeight - 520),
      ),
    );
    final top = Row(
      children: [
        IconButton(
          tooltip: 'Cerrar reproductor',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: _back,
          color: Brasa.cream,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) => Text(
              brasaStatusLine(c, c.nowTrack, null),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Brasa.mono(11, color: Brasa.cloud),
            ),
          ),
        ),
        Builder(
          builder: (b) => IconButton(
            tooltip: 'Más acciones',
            icon: const Icon(Icons.more_horiz_rounded, color: Brasa.cream),
            iconSize: 24,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: track == null
                ? null
                : () {
                    final box = b.findRenderObject()! as RenderBox;
                    showSongCard(
                      context,
                      c,
                      track!,
                      box.localToGlobal(box.size.bottomLeft(Offset.zero)),
                      openQueue: () => scope.onSection?.call(5),
                      extras: [
                        (
                          label: 'Ver portada',
                          icon: Icons.image_outlined,
                          run: () => scope.setModernView(0),
                        ),
                        (
                          label: 'Ver vinilo',
                          icon: Icons.album_outlined,
                          run: () => scope.setModernView(1),
                        ),
                        (
                          label: 'Ver casete',
                          icon: Icons.album_rounded,
                          run: () => scope.setModernView(2),
                        ),
                      ],
                    );
                  },
          ),
        ),
      ],
    );
    final go = scope.onSection;
    final body = ListenableBuilder(
      listenable: c,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: BrasaPlayerCover(
                scope: scope,
                track: track,
                side: side,
                radius: 24,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (track?.title ?? 'Nada sonando').trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Brasa.serif(30, height: 1.1),
                      ),
                      brasaArtistLine(c, scope, track, 16),
                    ],
                  ),
                ),
                BrasaHeart(controller: c, track: track),
              ],
            ),
            BrasaLyricsFeed(
              controller: c,
              builder: (context, lines, active) {
                if (lines.isEmpty) return const SizedBox.shrink();
                final rows = <Widget>[];
                final from = active < 0 ? 0 : active - 1;
                for (
                  var i = math.max(0, from);
                  i < math.min(lines.length, from + 2);
                  i++
                ) {
                  if (lines[i].text.trim().isEmpty) continue;
                  final isActive = i == active;
                  rows.add(
                    brasaLyricLine(
                      lines[i].text,
                      isActive
                          ? Brasa.serif(24, height: 1.2)
                          : Brasa.serif(
                              20,
                              height: 1.2,
                              color: Brasa.cream.withValues(alpha: .4),
                            ),
                      accent: isActive,
                      maxLines: 2,
                    ),
                  );
                }
                if (rows.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: RepaintBoundary(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: rows,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 0,
              children: brasaChips(scope, track, always: true),
            ),
            const SizedBox(height: 4),
            BrasaSeekBar(
              controller: c,
              liveDuration: scope.liveDuration,
              height: 6,
            ),
            const SizedBox(height: 8),
            BrasaTransport(controller: c),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                BrasaIconButton(
                  icon: Icons.lyrics_outlined,
                  tooltip: 'Letras',
                  onPressed: go == null ? null : () => go(6),
                ),
                BrasaIconButton(
                  icon: Icons.queue_music_rounded,
                  tooltip: 'Cola',
                  onPressed: go == null ? null : () => go(5),
                ),
                BrasaIconButton(
                  icon: Icons.tune_rounded,
                  tooltip: 'Ecualizador',
                  onPressed: go == null ? null : () => go(13),
                ),
                BrasaMuteButton(controller: c),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    return Column(
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: top),
        Expanded(child: SingleChildScrollView(child: body)),
        _QueueHandle(scope: scope),
      ],
    );
  }
}

/// Bottom handle "Cola · N pistas" that opens the queue sheet.
class _QueueHandle extends StatelessWidget {
  const _QueueHandle({required this.scope});
  final PlayerScope scope;

  @override
  Widget build(BuildContext context) {
    final c = scope.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final left = math.max(
          0,
          c.queue.length - math.max(0, c.queueIndex + 1),
        );
        final listeners = brasaJamListeners(scope.jam);
        final label = StringBuffer(
          'Cola · $left ${left == 1 ? 'pista' : 'pistas'}',
        );
        if (listeners > 0) {
          label.write(
            ' · Jam con $listeners ${listeners == 1 ? 'persona' : 'personas'}',
          );
        }
        return Material(
          color: Brasa.graphite,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            onTap: () => showBrasaQueueSheet(
              context,
              controller: c,
              jam: scope.jam,
              onJam: () => scope.onSection?.call(9),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Brasa.steel,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      label.toString(),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Brasa.sans(14, weight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
