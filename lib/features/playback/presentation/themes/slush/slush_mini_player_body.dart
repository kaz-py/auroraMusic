import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_download_button.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_desktop_controls.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_look.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_parts.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_seek_bar.dart';

/// Inner width (without outline or padding) from which mobile adds «next»;
/// below it, swiping is enough.
const double _kNextMinInner = 330;

// Fixed width of the wide row (cover 52 + 14 + 6 + shuffle 44 + previous 44
// + play 52 + next 44 + heart 44) and the minimum title width before the
// controls fold.
const double _kWideFixed = 300 + 44, _kTitleMin = 140;

class SlushMiniBody extends StatelessWidget {
  const SlushMiniBody({
    super.key,
    required this.state,
    required this.actions,
    required this.wide,
    required this.look,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final bool wide;
  final SlushMiniPlayerLook look;

  @override
  Widget build(BuildContext context) {
    final track = state.track!;
    final reduce = SlushMotion.reduce(context);
    final cover = wide ? 56.0 : 48.0;
    final pad = wide ? 16.0 : 12.0;

    Widget swap(Widget child) => AnimatedSwitcher(
      duration: reduce ? SlushMotion.reduced : SlushMotion.sectionIn,
      reverseDuration: SlushMotion.sectionOut,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) =>
          SlushMotion.fadeSlide(animation, child, reduced: reduce),
      child: KeyedSubtree(key: ValueKey(track.id), child: child),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 10 : 8, pad, wide ? 8 : 6),
      child: LayoutBuilder(
        builder: (context, box) {
          final next = wide || box.maxWidth >= _kNextMinInner;
          // Spare width for the desktop controls after the cover, transport
          // and a minimum title; they fold on their own.
          final room = box.maxWidth - _kWideFixed - _kTitleMin;
          final full = miniDesktopFull(actions);
          final noSlider = miniDesktopNoSlider(actions);
          final controls = room >= full
              ? full
              : room >= noSlider
              ? noSlider
              : kMiniControlTarget;
          // Time only if the controls fit whole with their width to spare.
          final showTime = wide && room >= full + kMiniTimeWidth + 8;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: MiniPlayerInfoTap(
                        actions: actions,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            swap(
                              SlushMiniCover(
                                track: track,
                                size: cover,
                                stroke: look.stroke,
                              ),
                            ),
                            SizedBox(width: wide ? 14 : 10),
                            Flexible(
                              child: swap(
                                SlushMiniTitles(
                                  state: state,
                                  actions: actions,
                                  track: track,
                                  look: look,
                                  wide: wide,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (showTime) ...[
                    MiniPlayerTime(state: state, color: look.sub),
                    const SizedBox(width: 6),
                  ],
                  if (wide) ...[
                    SizedBox(
                      width: controls,
                      child: MiniPlayerDesktopControls(
                        state: state,
                        actions: actions,
                        color: look.fg,
                      ),
                    ),
                    // Shuffle: only in the wide row; active = accent colour
                    // (playFill) and a dot, so it does not rely on hue alone.
                    SlushMiniIconAction(
                      tooltip: state.shuffle
                          ? 'Aleatorio (activado)'
                          : 'Aleatorio',
                      icon: Icons.shuffle_rounded,
                      color: state.shuffle ? look.accent : look.fg,
                      dot: state.shuffle,
                      onTap: state.canShuffle ? actions.toggleShuffle : null,
                    ),
                    SlushMiniIconAction(
                      tooltip: state.previousLabel(),
                      icon: Icons.skip_previous_rounded,
                      color: look.fg,
                      onTap: state.hasPrevious ? actions.previous : null,
                    ),
                  ],
                  SlushMiniPlayButton(
                    state: state,
                    look: look,
                    size: wide ? 52 : 44,
                    onTap: state.canTogglePlay ? actions.togglePlay : null,
                  ),
                  if (next)
                    SlushMiniIconAction(
                      tooltip: state.nextLabel(),
                      icon: state.jamVoteSkip
                          ? Icons.how_to_vote_outlined
                          : Icons.skip_next_rounded,
                      color: look.fg,
                      onTap: state.hasNext ? actions.next : null,
                    ),
                  MiniDownloadButton(
                    state: state,
                    actions: actions,
                    color: look.fg,
                  ),
                  SlushMiniHeart(
                    liked: state.liked,
                    look: look,
                    onTap: actions.toggleLike,
                  ),
                ],
              ),
              SizedBox(height: state.canSeek ? 0 : (wide ? 8 : 6)),
              SlushMiniSeekBar(
                progress: state.progress,
                canSeek: state.canSeek,
                thin: !wide,
                look: look,
                onSeek: actions.seek,
              ),
            ],
          );
        },
      ),
    );
  }
}
