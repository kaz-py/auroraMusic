/// Desktop «Reproduciendo» page of the Modern theme, following the board:
/// big cover with the view switch, track info, «el hilo» and the transport.
/// The queue / now playing / lyrics panel lives in the shell aside.
/// Owner: Modern theme.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/presentation/player/player_theme.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_player_info.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_player_parts.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_player_thread.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_player_transport.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_view_switch.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/follow_widgets.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';

/// Cover side on the board.
const double kModernDesktopCover = 380;

/// Section ids the transport opens.
const int _kLyricsSection = 6, _kEqualizerSection = 13;

/// Gap between cover and info, and between the page blocks.
const double _kColumnGap = 40, _kBlockGap = 28;

class ModernDesktopPlayer extends StatelessWidget {
  const ModernDesktopPlayer({
    super.key,
    required this.scope,
    required this.track,
    required this.constraints,
  });

  final PlayerScope scope;
  final Track? track;
  final BoxConstraints constraints;

  AppController get c => scope.controller;

  @override
  Widget build(BuildContext context) {
    final t = track;
    final side = math.max(
      200.0,
      math.min(
        kModernDesktopCover,
        math.min(constraints.maxWidth * .42, constraints.maxHeight - 330),
      ),
    );
    final Widget cover = scope.modernPhoto && t != null
        ? scope.seekable(c, side, ModernCover(track: t, size: side, radius: 24))
        : scope.record(
            context,
            c,
            t,
            side,
            modernDiscStyle(Cristal.of(context)),
          );
    final name = primaryArtist(t?.artist ?? '');
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(48, 32, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: side,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    cover,
                    Positioned(
                      bottom: 16,
                      child: ModernViewSwitch(
                        selected: scope.modernPhoto
                            ? kModernViewCover
                            : scope.cassette
                            ? kModernViewCassette
                            : kModernViewVinyl,
                        onSelect: scope.setModernView,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _kColumnGap),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => ModernPlayerInfo(
                    controller: c,
                    track: t,
                    titleSize: box.maxWidth < 480 ? 48 : kModernPlayerTitleSize,
                    followButton: scope.follow != null && name.isNotEmpty
                        ? FollowButton(service: scope.follow!, name: name)
                        : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: _kBlockGap),
          ListenableBuilder(
            listenable: c.audio,
            builder: (context, _) {
              final state = MiniPlayerState.fromController(c, jam: scope.jam);
              final actions = MiniPlayerActions.forController(
                c,
                jam: scope.jam,
                openPlayer: () {},
                openLyrics: () => scope.onSection?.call(_kLyricsSection),
                openEqualizer: () => scope.onSection?.call(_kEqualizerSection),
              );
              final start = c.queueIndex < 0 ? 0 : c.queueIndex + 1;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ModernPlayerThread(
                    state: state,
                    actions: actions,
                    upNext: c.queue.skip(start).toList(),
                    reasons: c.personalDjReasons,
                    onPlayNext: (next) {
                      final i = c.queue.indexOf(next, start);
                      if (i >= 0) c.playQueueAt(i);
                    },
                  ),
                  const SizedBox(height: _kBlockGap),
                  ModernPlayerTransport(
                    state: state,
                    actions: actions,
                    repeat: c.repeat,
                    onRepeat: c.cycleRepeat,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
