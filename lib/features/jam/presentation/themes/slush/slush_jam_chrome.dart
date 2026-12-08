import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';

const _tones = [
  Slush.yellow,
  Slush.lilac,
  Slush.mint,
  Slush.orange,
  Color(0xff9db4f2),
];
Color slushJamTone(String name) =>
    _tones[name.codeUnits.fold(0, (a, b) => a + b) % _tones.length];

/// Page container: vivid in light mode; paper in dark mode (the colour tint
/// does not reach paper) with a `lineSoft` container border.
Color slushJamSurface(BuildContext context, Color vivid) =>
    Theme.of(context).brightness == Brightness.dark
    ? context.slush.paper
    : vivid;

BoxDecoration slushJamDecoration(
  BuildContext context,
  Color color,
  double r, {
  bool shadow = false,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(r),
  border: Border.fromBorderSide(context.slush.borderSoft),
  boxShadow: shadow ? context.slush.shadows : null,
);

/// Giant «JAM» header with a blue wave behind and an «EN VIVO» sticker. The
/// headline shrinks (never overflows) and never scales past 1.3.
class SlushJamHero extends StatelessWidget {
  const SlushJamHero({super.key, this.live = true});
  final bool live;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < Breakpoints.compact;
      final size = compact ? 96.0 : 140.0;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: size * .14,
            child: SlushWave(height: size),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'JAM',
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.3),
              style: Theme.of(
                context,
              ).textTheme.displayLarge?.copyWith(fontSize: size, height: .95),
            ),
          ),
          // Fewer stickers on narrow screens: just the wave.
          if (live && !compact)
            Positioned(
              left: size * 1.8,
              top: 0,
              child: const SlushSticker('EN VIVO', size: 84),
            ),
        ],
      );
    },
  );
}

class SlushJamAvatar extends StatelessWidget {
  const SlushJamAvatar(this.name, this.image, {super.key});
  final String name;
  final Uint8List? image;
  static const size = 44.0;
  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: slushJamTone(name),
          shape: BoxShape.circle,
          border: Border.fromBorderSide(context.slush.border),
        ),
        child: image == null
            ? Text(
                initial,
                style: const TextStyle(
                  fontFamily: 'Bricolage Grotesque',
                  fontWeight: FontWeight.w800,
                  fontVariations: [FontVariation('wght', 800)],
                  fontSize: 18,
                  color: Slush.ink,
                ),
              )
            : ClipOval(
                child: Image.memory(
                  image!,
                  width: size - 4,
                  height: size - 4,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      Text(initial, style: const TextStyle(color: Slush.ink)),
                ),
              ),
      ),
    );
  }
}

/// «Pop» entrance for the confirmation sticker: 280 ms, scale .9→1 and a
/// ±.04 rotation. Only the first time in the session; no animation with
/// reduced motion.
class SlushJamPopIn extends StatefulWidget {
  const SlushJamPopIn({super.key, required this.child});
  final Widget child;
  static bool _played = false;
  @override
  State<SlushJamPopIn> createState() => _PopInState();
}

class _PopInState extends State<SlushJamPopIn> {
  late final bool _play;
  @override
  void initState() {
    super.initState();
    _play = !SlushJamPopIn._played;
    SlushJamPopIn._played = true;
  }

  @override
  Widget build(BuildContext context) {
    if (!_play || SlushMotion.reduce(context)) return widget.child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: SlushMotion.easeOut,
      child: widget.child,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.rotate(
          angle: -.04 * (1 - t),
          child: Transform.scale(scale: .9 + .1 * t, child: child),
        ),
      ),
    );
  }
}

/// Two columns from 900 px, one column below; margin and maximum width from
/// tokens.
class SlushJamColumns extends StatelessWidget {
  const SlushJamColumns({super.key, required this.left, required this.right});
  final Widget left, right;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: EdgeInsets.all(SlushSpacing.margin(box.maxWidth)),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Breakpoints.isWide(box.maxWidth)
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: left),
                    const SizedBox(width: SlushSpacing.s24),
                    Expanded(flex: 9, child: right),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    left,
                    const SizedBox(height: SlushSpacing.s24),
                    right,
                  ],
                ),
        ),
      ),
    ),
  );
}
