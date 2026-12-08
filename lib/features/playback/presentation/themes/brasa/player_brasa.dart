/// Owner: Brasa theme.
///
/// Owns Vinyl Mode / the full player (section 4): layout and disc painting.
/// Desktop: central column with status, 380 cover with glow, serif title,
/// chips and a lyrics preview, plus a floating transport bar.
/// Mobile: 268 cover, 2-line lyrics, chips, filament, transport and queue
/// sheet. The vinyl and cassette views are still available (default cover).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/features/playback/presentation/themes/brasa/brasa_player_parts.dart';
import 'package:aurora_music/features/playback/presentation/themes/brasa/player_brasa_mobile.dart';
import 'package:aurora_music/features/playback/presentation/themes/brasa/player_brasa_shared.dart';
import 'package:aurora_music/features/playback/presentation/player/player_theme.dart';

/// Brasa: implementación de [PlayerTheme].
const PlayerTheme brasaPlayer = BrasaPlayerTheme();

class BrasaPlayerTheme extends PlayerTheme {
  const BrasaPlayerTheme();

  @override
  double get compactBreakpoint => 760;

  @override
  bool get rebuildsOnAudio => false;

  @override
  Widget buildLayout(
    BuildContext context,
    PlayerScope scope,
    Track? track,
    bool compact,
    BoxConstraints constraints,
  ) => compact
      ? BrasaPlayerMobile(scope: scope, track: track, constraints: constraints)
      : _BrasaDesktop(scope: scope, track: track);
}

// ---------------------------------------------------------------- escritorio

class _BrasaDesktop extends StatelessWidget {
  const _BrasaDesktop({required this.scope, required this.track});
  final PlayerScope scope;
  final Track? track;

  @override
  Widget build(BuildContext context) {
    final c = scope.controller;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 1000;
        final side = math.max(
          160.0,
          math.min(380.0, math.min(box.maxWidth * .46, box.maxHeight - 220)),
        );
        final status = ListenableBuilder(
          listenable: c,
          builder: (context, _) => Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Brasa.ember,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  brasaStatusLine(c, c.nowTrack, scope.jam),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Brasa.mono(11, color: Brasa.cloud),
                ),
              ),
            ],
          ),
        );
        final header = Row(
          children: [
            Expanded(child: status),
            const SizedBox(width: 12),
            BrasaViewSwitch(scope: scope),
            const SizedBox(width: 8),
            BrasaSleepChip(controller: c),
          ],
        );
        final info = ListenableBuilder(
          listenable: c,
          builder: (context, _) => _DesktopInfo(
            scope: scope,
            track: track,
            titleSize: wide ? 52 : 40,
          ),
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(32, 20, 32, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(
                child: LayoutBuilder(
                  builder: (context, area) => SingleChildScrollView(
                    clipBehavior: Clip.none,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: area.maxHeight),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            BrasaPlayerCover(
                              scope: scope,
                              track: track,
                              side: side,
                              radius: 24,
                            ),
                            SizedBox(width: wide ? 56 : 32),
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 560,
                                ),
                                child: info,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _DesktopBar(scope: scope, track: track),
            ],
          ),
        );
      },
    );
  }
}

class _DesktopInfo extends StatelessWidget {
  const _DesktopInfo({
    required this.scope,
    required this.track,
    required this.titleSize,
  });
  final PlayerScope scope;
  final Track? track;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final c = scope.controller;
    final meta = brasaMetaLine(c, track);
    final chips = brasaChips(scope, track);
    final dim = Brasa.serif(28, color: Brasa.cream.withValues(alpha: .4));
    final live = Brasa.serif(36);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (meta != null) ...[
          Text(
            meta,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Brasa.mono(12),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          (track?.title ?? 'Nada sonando').trim(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Brasa.serif(titleSize, height: 1.06),
        ),
        const SizedBox(height: 4),
        brasaArtistLine(
          c,
          scope,
          track,
          20,
          trailing: BrasaHeart(controller: c, track: track),
        ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 4, children: chips),
        ],
        BrasaLyricsFeed(
          controller: c,
          builder: (context, lines, active) {
            if (lines.isEmpty) return const SizedBox.shrink();
            final from = active < 0 ? 0 : active - 1;
            final shown = <Widget>[];
            for (
              var i = math.max(0, from);
              i < math.min(lines.length, from + 4);
              i++
            ) {
              if (lines[i].text.trim().isEmpty) continue;
              final isActive = i == active;
              shown.add(
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: brasaLyricLine(
                    lines[i].text,
                    isActive ? live : dim,
                    accent: isActive,
                  ),
                ),
              );
            }
            if (shown.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 20),
              child: RepaintBoundary(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: shown,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Barra flotante de transporte (radio 20, sombra flotante, filo 7 %).
class _DesktopBar extends StatelessWidget {
  const _DesktopBar({required this.scope, required this.track});
  final PlayerScope scope;
  final Track? track;

  @override
  Widget build(BuildContext context) {
    final c = scope.controller;
    final go = scope.onSection;
    return Container(
      decoration: BoxDecoration(
        color: Brasa.bar,
        borderRadius: BorderRadius.circular(20),
        boxShadow: Brasa.floatShadow,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x12FFFFFF)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: BrasaHeart(controller: c, track: track),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width >= 1200 ? 520 : 340,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BrasaTransport(controller: c, playSize: 56, spread: false),
                  BrasaSeekBar(controller: c, liveDuration: scope.liveDuration),
                ],
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  alignment: WrapAlignment.end,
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}
