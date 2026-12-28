/// «El hilo» of the Modern desktop player: capsules with the next tracks, the
/// progress wave with the faint look-ahead waves beside it, and the times.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_up_next.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';

/// Share (flex out of 100) of the current track in the thread.
const int kModernThreadCurrentFlex = 52;

/// Flex of each upcoming slot (the remaining 48 split in three).
const int kModernThreadNextFlex = 16;

/// Gap between thread slots.
const double kModernThreadGap = 10;

/// Height of the wave row.
const double kModernThreadWaveHeight = 60;

class ModernPlayerThread extends StatelessWidget {
  const ModernPlayerThread({
    super.key,
    required this.state,
    required this.actions,
    required this.upNext,
    required this.reasons,
    required this.onPlayNext,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final List<Track> upNext;

  /// Why each upcoming track is there, by track id.
  final Map<String, String> reasons;
  final ValueChanged<Track> onPlayNext;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final track = state.track;
    if (track == null) return const SizedBox.shrink();
    final shown = upNext.take(kModernUpNextMax).toList();
    final known = state.duration > Duration.zero;
    final timeStyle = Cristal.mono(13, color: c.text2, tracking: 0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ModernUpNextRow(
          tracks: shown,
          subtitles: reasons,
          onTap: onPlayNext,
          padding: const EdgeInsets.only(bottom: kModernThreadGap),
          height: 50,
          currentFlex: kModernThreadCurrentFlex,
          nextFlex: kModernThreadNextFlex,
          gap: kModernThreadGap,
        ),
        SizedBox(
          height: kModernThreadWaveHeight,
          child: Row(
            children: [
              Expanded(
                flex: kModernThreadCurrentFlex,
                child: ModernWaveSeekBar(
                  progress: state.progress,
                  seed: track.id,
                  height: kModernThreadWaveHeight,
                  onSeek: state.canSeek ? actions.seek : null,
                  semanticsLabel: 'Progreso de ${track.title}',
                ),
              ),
              for (final t in shown) ...[
                const SizedBox(width: kModernThreadGap),
                Expanded(
                  flex: kModernThreadNextFlex,
                  child: ExcludeSemantics(
                    child: ModernNextWave(
                      seed: t.id,
                      height: kModernThreadWaveHeight / 2,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: kModernThreadGap),
        Row(
          children: [
            Expanded(
              flex: kModernThreadCurrentFlex,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    miniClock(known ? state.elapsed : Duration.zero),
                    style: timeStyle,
                  ),
                  Text(
                    known ? miniClock(state.duration) : '--:--',
                    style: timeStyle,
                  ),
                ],
              ),
            ),
            Spacer(flex: 100 - kModernThreadCurrentFlex),
          ],
        ),
      ],
    );
  }
}
