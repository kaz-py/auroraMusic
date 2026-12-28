/// «El hilo» of the Modern player: small grey capsules above the player with
/// the next tracks, and the faint look-ahead waves inside the player capsule.
/// Owner: Modern theme.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Share of the player width (flex out of 100) taken by the current track in
/// both the capsule row and the wave row.
const int kModernCurrentFlex = 46;

/// Flex of each next-track slot.
const int kModernNextFlex = 18;

/// Most next-track slots shown.
const int kModernUpNextMax = 3;

/// Capsule row above the player. The first [kModernCurrentFlex] share stays
/// empty so each capsule sits above its wave.
class ModernUpNextRow extends StatelessWidget {
  const ModernUpNextRow({
    super.key,
    required this.tracks,
    this.onTap,
    this.subtitles = const {},
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 8),
    this.height = 46,
    this.currentFlex = kModernCurrentFlex,
    this.nextFlex = kModernNextFlex,
    this.gap = 8,
    this.floating = false,
  });

  /// Capsules of the floating player: filled, with a shadow, and the current
  /// share measured on the whole width ([currentFlex] percent), as in the
  /// board.
  final bool floating;

  final List<Track> tracks;

  /// Second line per track id (why it is next); the artist when missing.
  final Map<String, String> subtitles;
  final EdgeInsetsGeometry padding;
  final double height;
  final int currentFlex, nextFlex;
  final double gap;

  /// Called with the tapped track (null: capsules are not interactive).
  final ValueChanged<Track>? onTap;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final shown = tracks.take(kModernUpNextMax).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    // A second line does not fit the capsule with large text.
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Padding(
      padding: padding,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, box) {
            final slot = floating
                ? (box.maxWidth * (1 - currentFlex / 100) -
                          gap * kModernUpNextMax) /
                      kModernUpNextMax
                : (box.maxWidth - gap * shown.length) *
                      nextFlex /
                      (currentFlex + nextFlex * shown.length);
            return Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (final (i, t) in shown.indexed) ...[
                  if (i > 0) SizedBox(width: gap),
                  SizedBox(width: slot, child: _capsule(c, t, largeText)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _capsule(Cristal c, Track t, bool largeText) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      shadows: floating
          ? [
              BoxShadow(
                color: c.pillShadow,
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ]
          : null,
    ),
    // Its own Material: the decoration would otherwise be painted under the
    // shell backdrop.
    child: Material(
      color: floating ? c.pill : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: floating ? c.pillBorder : c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap == null ? null : () => onTap!(t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 14, 0),
          child: Row(
            children: [
              ClipOval(
                child: Artwork(
                  track: t,
                  size: 30,
                  artworkContext: ArtworkContext.thumbnail,
                  radius: 15,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cristal.ui(
                        13,
                        weight: 700,
                        color: c.text,
                        height: 1.15,
                      ),
                    ),
                    if (!largeText)
                      Text(
                        subtitles[t.id] ?? t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(
                          12,
                          weight: 500,
                          color: c.text2,
                          height: 1.15,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Faint decorative wave of one upcoming track, with a left divider.
class ModernNextWave extends StatelessWidget {
  const ModernNextWave({
    super.key,
    required this.seed,
    this.height = 24,
    this.bars,
  });
  final String seed;
  final double height;

  /// Most bars drawn, in the shape of the player capsule (at most two thirds
  /// of [height]); `null` fills the width.
  final int? bars;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final phase = seed.hashCode % 97 / 10;
    return Container(
      height: height,
      padding: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.border)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final fit = math.max(4, ((box.maxWidth - 6) / 4).floor());
          final n = bars == null ? fit : math.min(bars!, fit);
          final peaks = bars == null
              ? null
              : modernThreadPeaks(n, phase: phase, height: height * 2 / 3);
          return Row(
            children: [
              for (var i = 0; i < n; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  child: Center(
                    child: Container(
                      height: peaks != null
                          ? peaks[i] * height * 2 / 3
                          : height / 6 +
                                height /
                                    2 *
                                    (math.sin(i * .37 + phase) *
                                            math.cos(i * .13 + phase * 2))
                                        .abs(),
                      decoration: BoxDecoration(
                        color: c.text3.withValues(alpha: .3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
