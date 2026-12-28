/// Window backdrop of the Modern shell: the two soft ellipses of the boards,
/// placed per page. Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/cover_backdrop_source.dart';

/// One CSS `radial-gradient(rx ry at x% y%, colour, transparent stop)`.
@immutable
class ModernAuraBlob {
  const ModernAuraBlob(this.x, this.y, this.rx, this.ry, [this.stop = .7]);

  /// Centre as fractions of the window, radii in pixels.
  final double x, y, rx, ry, stop;

  static ModernAuraBlob lerp(ModernAuraBlob a, ModernAuraBlob b, double t) {
    double mix(double from, double to) => from + (to - from) * t;
    return ModernAuraBlob(
      mix(a.x, b.x),
      mix(a.y, b.y),
      mix(a.rx, b.rx),
      mix(a.ry, b.ry),
      mix(a.stop, b.stop),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ModernAuraBlob &&
      other.x == x &&
      other.y == y &&
      other.rx == rx &&
      other.ry == ry &&
      other.stop == stop;

  @override
  int get hashCode => Object.hash(x, y, rx, ry, stop);
}

/// The warm blob (cover colour) and the cool one.
@immutable
class ModernAuraLayout {
  const ModernAuraLayout(this.warm, [this.cool = _cool]);

  final ModernAuraBlob warm, cool;

  static const _cool = ModernAuraBlob(.92, .36, 640, 480);

  /// Phone boards.
  static const phone = ModernAuraLayout(
    ModernAuraBlob(.2, 0, 360, 320),
    ModernAuraBlob(1, .4, 300, 300),
  );

  static const _byDefault = ModernAuraLayout(ModernAuraBlob(.3, 0, 760, 560));

  static const _bySection = <int, ModernAuraLayout>{
    0: ModernAuraLayout(ModernAuraBlob(.18, .08, 760, 560)),
    3: ModernAuraLayout(ModernAuraBlob(.2, .1, 640, 480)),
    4: ModernAuraLayout(ModernAuraBlob(.22, .3, 900, 700)),
    7: ModernAuraLayout(ModernAuraBlob(.7, .1, 600, 460)),
    8: ModernAuraLayout(ModernAuraBlob(.7, 0, 700, 520)),
    9: ModernAuraLayout(ModernAuraBlob(.2, .3, 640, 520)),
    12: ModernAuraLayout(ModernAuraBlob(.24, .22, 800, 560)),
    13: ModernAuraLayout(ModernAuraBlob(.5, .4, 700, 500)),
    14: ModernAuraLayout(ModernAuraBlob(.8, .3, 600, 480)),
    15: ModernAuraLayout(
      ModernAuraBlob(.18, .1, 760, 600),
      ModernAuraBlob(.88, .7, 700, 560, .72),
    ),
    16: ModernAuraLayout(
      ModernAuraBlob(.16, .12, 700, 520),
      ModernAuraBlob(.92, .4, 640, 480),
    ),
  };

  static ModernAuraLayout ofSection(int section) =>
      _bySection[section] ?? _byDefault;

  @override
  bool operator ==(Object other) =>
      other is ModernAuraLayout && other.warm == warm && other.cool == cool;

  @override
  int get hashCode => Object.hash(warm, cool);
}

/// Warm blob colour when the track has no cover: the board's own.
const kModernAuraWarm = Color(0xffd08a4e);
const _warmLight = Color(0xffe39a5a);
const _coolDark = Color(0xff3e5ba8);
const _coolLight = Color(0xff5b7fd6);

/// Alphas of the board tokens `--aura1a` and `--aura2a`.
const _warmAlpha = 0x3d / 255;
const _coolAlphaDark = 0x33 / 255;
const _coolAlphaLight = 0x2e / 255;

/// Warm aura colour of [track]'s cover, resolved from the shared cache; `null`
/// while there is none.
class ModernCoverColor extends StatefulWidget {
  const ModernCoverColor({
    super.key,
    required this.track,
    required this.builder,
  });

  final Track? track;
  final Widget Function(BuildContext context, Color? cover) builder;

  @override
  State<ModernCoverColor> createState() => _ModernCoverColorState();
}

class _ModernCoverColorState extends State<ModernCoverColor> {
  Color? _color;
  String? _key;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(ModernCoverColor old) {
    super.didUpdateWidget(old);
    if (old.track?.id != widget.track?.id ||
        old.track?.artworkUrl != widget.track?.artworkUrl) {
      _resolve();
    }
  }

  void _resolve() {
    final track = widget.track;
    final cache = CoverBackdropCache.shared;
    final key = track == null ? null : cache.keyOf(track);
    _key = key;
    if (track == null || key == null) {
      _color = null;
      return;
    }
    final hit = cache.peek(track);
    if (hit != null) {
      _color = modernAuraColors(hit.samples).$1;
      return;
    }
    cache.load(track).then((data) {
      if (!mounted || _key != key) return;
      setState(
        () => _color = data == null ? null : modernAuraColors(data.samples).$1,
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _color);
}

/// Canvas plus the two blobs behind the whole window. Animates only when the
/// cover colour or the page layout changes.
class ModernShellAura extends StatelessWidget {
  const ModernShellAura({
    super.key,
    required this.track,
    required this.layout,
    required this.child,
  });

  final Track? track;
  final ModernAuraLayout layout;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final instant = modernReduceEffects(context);
    return ModernCoverColor(
      track: track,
      builder: (context, cover) => TweenAnimationBuilder<_AuraState>(
        tween: _AuraTween(
          end: _AuraState(
            (cover ?? (c.dark ? kModernAuraWarm : _warmLight)).withValues(
              alpha: _warmAlpha,
            ),
            (c.dark ? _coolDark : _coolLight).withValues(
              alpha: c.dark ? _coolAlphaDark : _coolAlphaLight,
            ),
            layout,
          ),
        ),
        duration: instant ? Duration.zero : const Duration(milliseconds: 500),
        builder: (context, state, child) => Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: _AuraPainter(state, c.canvas)),
            ),
            child!,
          ],
        ),
        child: child,
      ),
    );
  }
}

@immutable
class _AuraState {
  const _AuraState(this.warm, this.cool, this.layout);
  final Color warm, cool;
  final ModernAuraLayout layout;

  // Value equality: an identical target must not restart the tween.
  @override
  bool operator ==(Object other) =>
      other is _AuraState &&
      other.warm == warm &&
      other.cool == cool &&
      other.layout == layout;

  @override
  int get hashCode => Object.hash(warm, cool, layout);
}

class _AuraTween extends Tween<_AuraState> {
  _AuraTween({required _AuraState super.end}) : super(begin: end);

  @override
  _AuraState lerp(double t) => _AuraState(
    Color.lerp(begin!.warm, end!.warm, t)!,
    Color.lerp(begin!.cool, end!.cool, t)!,
    ModernAuraLayout(
      ModernAuraBlob.lerp(begin!.layout.warm, end!.layout.warm, t),
      ModernAuraBlob.lerp(begin!.layout.cool, end!.layout.cool, t),
    ),
  );
}

/// Paints one board ellipse of [color] over [size].
void paintModernAuraBlob(
  Canvas canvas,
  Size size,
  ModernAuraBlob blob,
  Color color,
) {
  canvas
    ..save()
    ..clipRect(Offset.zero & size)
    ..translate(size.width * blob.x, size.height * blob.y)
    ..scale(1, blob.ry / blob.rx);
  final circle = Rect.fromCircle(center: Offset.zero, radius: blob.rx);
  canvas
    ..drawRect(
      circle,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
          stops: [0, blob.stop],
        ).createShader(circle),
    )
    ..restore();
}

class _AuraPainter extends CustomPainter {
  _AuraPainter(this.state, this.canvas);
  final _AuraState state;
  final Color canvas;

  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = canvas);
    // CSS paints the first listed gradient on top.
    paintModernAuraBlob(c, size, state.layout.cool, state.cool);
    paintModernAuraBlob(c, size, state.layout.warm, state.warm);
  }

  @override
  bool shouldRepaint(_AuraPainter old) =>
      old.state != state || old.canvas != canvas;
}
