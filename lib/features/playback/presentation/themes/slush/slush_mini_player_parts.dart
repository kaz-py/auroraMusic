import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/artist_text.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_look.dart';

class SlushMiniCover extends StatelessWidget {
  const SlushMiniCover({
    super.key,
    required this.track,
    required this.size,
    required this.stroke,
  });

  final Track track;
  final double size;
  final Color stroke;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: stroke, width: SlushStroke.base),
    ),
    child: Artwork(
      track: track,
      size: size - 2 * SlushStroke.base,
      radius: size,
    ),
  );
}

class SlushMiniTitles extends StatelessWidget {
  const SlushMiniTitles({
    super.key,
    required this.state,
    required this.actions,
    required this.track,
    required this.look,
    required this.wide,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final Track track;
  final SlushMiniPlayerLook look;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final error = miniSubtitleIsError(state);
    final titleSize = wide ? 15.0 : 14.0, subSize = wide ? 13.0 : 12.0;
    final line = Text(
      track.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: titleSize,
        height: 1.2,
        fontWeight: FontWeight.w800,
        color: look.fg,
      ),
    );
    final artist = ArtistText(
      track.artist,
      label: miniSubtitle(state),
      inline: true,
      onOpen: actions.openArtist,
      style: TextStyle(
        fontSize: subSize,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: look.sub,
      ),
    );
    final problem = Row(
      children: [
        Icon(Icons.error_outline_rounded, size: subSize + 2, color: look.sub),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            miniErrorNotice,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: subSize,
              height: 1.25,
              fontWeight: FontWeight.w800,
              color: look.sub,
            ),
          ),
        ),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [line, error ? problem : artist],
    );
  }
}

/// Circular sticker-relief button: sinks onto its shadow when pressed.
class SlushMiniPlayButton extends StatelessWidget {
  const SlushMiniPlayButton({
    super.key,
    required this.state,
    required this.look,
    required this.size,
    required this.onTap,
  });

  final MiniPlayerState state;
  final SlushMiniPlayerLook look;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final reduce = SlushMotion.reduce(context);
    final Widget icon;
    if (state.buffering) {
      icon = reduce
          ? Icon(Icons.more_horiz_rounded, color: look.playIcon, size: 26)
          : SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: look.playIcon,
              ),
            );
    } else {
      final playing = state.isPlaying;
      icon = Icon(
        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        key: ValueKey(playing),
        color: look.playIcon,
        size: 28,
      );
    }
    final tip = state.jamHostName != null
        ? 'Lo controla ${state.jamHostName}'
        : state.isPlaying
        ? 'Pausar'
        : 'Reproducir';
    return Tooltip(
      message: tip,
      child: Opacity(
        opacity: onTap == null ? .45 : 1,
        child: SlushPressable(
          onTap: onTap,
          semanticLabel: tip,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: look.playFill,
              shape: CircleBorder(
                side: BorderSide(color: look.stroke, width: SlushStroke.base),
              ),
            ),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: AnimatedSwitcher(
                  duration: reduce ? SlushMotion.reduced : SlushMotion.select,
                  switchInCurve: SlushMotion.easeOut,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: reduce
                        ? child
                        : ScaleTransition(
                            scale: Tween(begin: .8, end: 1.0).animate(a),
                            child: child,
                          ),
                  ),
                  child: icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SlushMiniIconAction extends StatelessWidget {
  const SlushMiniIconAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
    this.dot = false,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool dot;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Opacity(
      opacity: onTap == null ? .45 : 1,
      child: SlushPressable(
        elevation: SlushElevation.none,
        onTap: onTap,
        semanticLabel: tooltip,
        child: SizedBox.square(
          dimension: SlushControl.touch,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 28, color: color),
              if (dot)
                Positioned(
                  bottom: 4,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Sticker heart: when liked it fills pink and gives a short hop.
class SlushMiniHeart extends StatefulWidget {
  const SlushMiniHeart({
    super.key,
    required this.liked,
    required this.look,
    required this.onTap,
  });

  final bool liked;
  final SlushMiniPlayerLook look;
  final VoidCallback onTap;

  @override
  State<SlushMiniHeart> createState() => _HeartState();
}

class _HeartState extends State<SlushMiniHeart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didUpdateWidget(SlushMiniHeart old) {
    super.didUpdateWidget(old);
    if (widget.liked && !old.liked && !SlushMotion.reduce(context)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look, liked = widget.liked;
    final tip = liked ? 'Quitar de favoritos' : 'Guardar en favoritos';
    return Tooltip(
      message: tip,
      child: SlushPressable(
        elevation: SlushElevation.none,
        onTap: widget.onTap,
        semanticLabel: tip,
        child: ScaleTransition(
          scale: TweenSequence([
            TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.22), weight: 40),
            TweenSequenceItem(tween: Tween(begin: 1.22, end: 1.0), weight: 60),
          ]).chain(CurveTween(curve: SlushMotion.easeOut)).animate(_pop),
          child: SizedBox.square(
            dimension: SlushControl.touch,
            child: Center(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: liked ? Slush.pink : look.heartFill,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: look.stroke,
                      width: SlushStroke.base,
                    ),
                  ),
                ),
                child: SizedBox.square(
                  dimension: 34,
                  child: Icon(
                    liked ? Icons.favorite_rounded : Icons.favorite_border,
                    size: 18,
                    color: liked ? Slush.ink : look.fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
