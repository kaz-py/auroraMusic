import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/friends/presentation/friends_page.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/features/studio/presentation/studio_transport.dart'
    show transportJamAudio;
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_style.dart';

class _SlushThumb extends SliderComponentShape {
  const _SlushThumb(this.line);
  final Color line;
  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(11);
  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    canvas.drawCircle(center, 10, Paint()..color = Slush.lime);
    canvas.drawCircle(
      center,
      10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = SlushStroke.base
        ..color = line,
    );
  }
}

/// Progress bar: violet fill, paper track, lime thumb and times.
class SlushProgressBar extends StatelessWidget {
  const SlushProgressBar({super.key, required this.controller});
  final AppController controller;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = context.slush;
    return ListenableBuilder(
      listenable: c.audio,
      builder: (context, _) {
        final duration = c.audio.duration > Duration.zero
            ? c.audio.duration
            : c.currentTrack?.duration ?? Duration.zero;
        final max = math.max(1, duration.inMilliseconds).toDouble();
        final pos = c.audio.position.inMilliseconds.toDouble().clamp(0.0, max);
        final left = Duration(milliseconds: (max - pos).round());
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: SlushControl.touch,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 12,
                  activeTrackColor: p.violetAccent,
                  // Dark: `lineSoft` track (3.8:1); paper would vanish.
                  inactiveTrackColor: slushIsDark(context)
                      ? p.lineSoft
                      : p.paper,
                  thumbShape: _SlushThumb(p.line),
                  overlayShape: SliderComponentShape.noOverlay,
                  trackShape: const RoundedRectSliderTrackShape(),
                ),
                child: Slider(
                  semanticFormatterCallback: (v) =>
                      'Ir a ${Duration(milliseconds: v.round()).inSeconds} segundos',
                  min: 0,
                  max: max,
                  value: pos,
                  onChanged: duration > Duration.zero
                      ? (v) => c.seek(Duration(milliseconds: v.round()))
                      : null,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    slushClock(c.audio.position),
                    style: slushTimeStyle(context),
                  ),
                  Text('-${slushClock(left)}', style: slushTimeStyle(context)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class SlushRoundButton extends StatelessWidget {
  const SlushRoundButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.big = false,
    this.on = false,
    this.fill,
    this.bare = false,
    this.squircle = false,
    this.size = SlushControl.bar,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  /// Play: lime with a hard shadow (circle; [squircle] on mobile, 76 radius 30).
  final bool big, on;
  final Color? fill;

  /// Glyph only (mobile controls); when active, regains the paper circle.
  final bool bare, squircle;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final dim = squircle ? 76.0 : (big ? size * 1.3 : size);
    final vivid = big || fill != null || on;
    final glyph = Icon(
      icon,
      size: dim * (squircle ? .46 : .5),
      color: vivid ? Slush.ink : p.ink,
    );
    final plain = bare && !vivid;
    return Tooltip(
      message: tooltip ?? '',
      child: SlushPressable(
        onTap: onTap,
        elevation: plain ? SlushElevation.none : SlushElevation.control,
        radius: squircle ? 30 : SlushRadius.pill,
        minSize: math.max(dim, SlushControl.touch),
        child: plain
            ? SizedBox.square(
                dimension: dim,
                child: Center(child: glyph),
              )
            : Material(
                color: big ? Slush.lime : fill ?? (on ? Slush.mint : p.paper),
                shape: squircle
                    ? RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                        side: p.border,
                      )
                    : CircleBorder(side: p.border),
                child: SizedBox.square(
                  dimension: dim,
                  child: Center(child: glyph),
                ),
              ),
      ),
    );
  }
}

/// Artist line for full players: same priority as `miniSubtitle` (Jam,
/// artist) but with the track painted by the screen.
String playerArtistLine(AppController c, JamController? jam, Track track) {
  if (transportJamAudio(c, jam)) return '${track.artist} \u00b7 Jam';
  return track.artist;
}

class SlushPlayerControls extends StatelessWidget {
  const SlushPlayerControls({
    super.key,
    required this.controller,
    this.jam,
    this.mobile = false,
  });
  final AppController controller;
  final JamController? jam;

  /// Mobile: five controls (shuffle, previous, squircle Play, next, repeat)
  /// glyph-only and spread across the full width; the heart lives in the
  /// headline.
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    const size = SlushControl.bar, gap = 10.0;
    final c = controller;
    final track = c.currentTrack;
    final liked = track != null && c.favoriteIds.contains(track.id);
    return ListenableBuilder(
      listenable: Listenable.merge([c, c.audio, ?jam]),
      builder: (context, _) {
        // With Jam audio the session permissions rule (like the mini player).
        final s = MiniPlayerState.fromController(c, jam: jam);
        final a = MiniPlayerActions.forController(
          c,
          jam: jam,
          openPlayer: () {},
        );
        final j = jam;
        final handsOff = s.jamAudio && !j!.canSkip;
        final votes = handsOff && j.service.rules.votes;
        final items = <Widget>[
          SlushRoundButton(
            icon: Icons.shuffle_rounded,
            tooltip: 'Aleatorio',
            on: c.shuffle,
            size: size,
            bare: mobile,
            onTap: () => c.setShuffle(!c.shuffle),
          ),
          SlushRoundButton(
            icon: Icons.skip_previous_rounded,
            tooltip: s.jamAudio ? 'No disponible en una Jam' : 'Anterior',
            size: size,
            bare: mobile,
            onTap: track == null || s.jamActive ? null : a.previous,
          ),
          SlushRoundButton(
            icon: c.audio.isPlaying
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            tooltip: s.jamHostName != null
                ? 'Lo controla ${s.jamHostName}'
                : c.audio.isPlaying
                ? 'Pausar'
                : 'Reproducir',
            big: true,
            squircle: mobile,
            size: size,
            onTap: s.canTogglePlay ? a.togglePlay : null,
          ),
          SlushRoundButton(
            icon: votes ? Icons.how_to_vote_outlined : Icons.skip_next_rounded,
            tooltip: !handsOff
                ? 'Siguiente'
                : votes
                ? 'Votar para saltar'
                : 'Lo controla ${j.hostName}',
            size: size,
            bare: mobile,
            onTap: !s.hasTrack || (s.jamAudio ? !s.hasNext : track == null)
                ? null
                : a.next,
          ),
          SlushRoundButton(
            icon: c.repeat == RepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            tooltip: 'Repetir',
            on: c.repeat != RepeatMode.off,
            size: size,
            bare: mobile,
            onTap: c.cycleRepeat,
          ),
          if (!mobile)
            SlushRoundButton(
              icon: liked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              tooltip: 'Me gusta',
              fill: liked ? Slush.orange : null,
              size: size,
              bare: mobile,
              onTap: track == null ? null : () => c.toggleFavorite(track),
            ),
          if (!mobile && track != null && !track.isLocal)
            FriendsGate(
              builder: (context, f) => SlushRoundButton(
                icon: Icons.send_rounded,
                tooltip: 'Enviar a un amigo',
                size: size,
                bare: mobile,
                onTap: () => showSendToFriendSheet(context, f, track),
              ),
            ),
        ];
        if (mobile) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: items,
          );
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              items[i],
            ],
          ],
        );
      },
    );
  }
}
