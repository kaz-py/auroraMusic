import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_body.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_look.dart';

class SlushMiniPlayer extends StatefulWidget {
  const SlushMiniPlayer({
    super.key,
    required this.state,
    required this.actions,
    required this.wide,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final bool wide;

  @override
  State<SlushMiniPlayer> createState() => _SlushMiniPlayerState();
}

class _SlushMiniPlayerState extends State<SlushMiniPlayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: SlushMotion.miniPlayerIn,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _in,
    curve: SlushMotion.easeOut,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (SlushMotion.reduce(context)) _in.duration = SlushMotion.reduced;
    _in.forward();
  }

  @override
  void dispose() {
    _curve.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.state.track;
    if (track == null) return const SizedBox.shrink();
    final wide = widget.wide;
    final p = context.slush;
    final reduce = SlushMotion.reduce(context);
    final radius = BorderRadius.circular(
      widget.state.cornerRadius ?? (wide ? 40 : 32),
    );

    final base = SlushMiniPlayerLook.of(context, wide: wide);
    final content = SlushMiniBody(
      state: widget.state,
      actions: widget.actions,
      wide: wide,
      look: base,
    );
    final face = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: RoundedRectangleBorder(borderRadius: radius, side: p.border),
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: base.fill,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
        child: content,
      ),
    );

    // Fixed hard shadow behind the face (no blur).
    const e = SlushElevation.card;
    Widget pill = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: e.offset.dx,
          top: e.offset.dy,
          right: -e.offset.dx,
          bottom: -e.offset.dy,
          child: DecoratedBox(
            decoration: BoxDecoration(color: p.shadow, borderRadius: radius),
          ),
        ),
        face,
      ],
    );

    const margin = 16.0;
    pill = Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? margin : 0,
        0,
        wide ? margin + e.offset.dx : e.offset.dx,
        wide ? SlushSpacing.s16 : SlushSpacing.s12,
      ),
      child: pill,
    );
    return FadeTransition(
      opacity: _curve,
      child: reduce
          ? pill
          : AnimatedBuilder(
              animation: _curve,
              child: pill,
              builder: (_, child) => Transform.translate(
                offset: Offset(0, 8 * (1 - _curve.value)),
                child: child,
              ),
            ),
    );
  }
}
