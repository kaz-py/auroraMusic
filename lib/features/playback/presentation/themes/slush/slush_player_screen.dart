import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/widgets/artist_text.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/shared/theme/accent_transition.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/song_card.dart';
import 'package:aurora_music/features/shell/presentation/themes/slush/slush_bars.dart'
    show SlushDotBackdrop;
import 'package:aurora_music/features/home/presentation/themes/slush/slush_home_widgets.dart'
    show SlushCover;
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_controls.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_header.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_lyrics.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_style.dart';

/// Full Vinyl player screen. [recordBuilder] paints the record (spin, seek and
/// cassette are managed by the player).
class SlushPlayerScreen extends StatelessWidget {
  const SlushPlayerScreen({
    super.key,
    required this.controller,
    required this.track,
    required this.compact,
    required this.recordBuilder,
    required this.onToggleCassette,
    required this.cassette,
    this.onSection,
    this.jam,
    this.onBack,
  });
  final AppController controller;
  final Track? track;
  final bool compact;
  final Widget Function(double size) recordBuilder;
  final VoidCallback onToggleCassette;
  final bool cassette;
  final ValueChanged<int>? onSection;

  /// With an active Jam: permissions and the «· Jam» label (see
  /// `playerArtistLine`).
  final JamController? jam;

  /// Mobile back arrow; by default it returns to Home.
  final VoidCallback? onBack;

  String get _source => track == null
      ? 'Nada sonando'
      : track!.isLocal
      ? 'Biblioteca local'
      : 'YouTube Music';

  bool get _flac => track?.localPath?.toLowerCase().endsWith('.flac') ?? false;

  /// «FLAC» when the file is one; otherwise the real source (no invented
  /// format or DAC that the app does not measure).
  String get _formatTag => _flac
      ? 'FLAC'
      : track == null
      ? 'SIN PISTA'
      : track!.isLocal
      ? 'LOCAL'
      : 'YOUTUBE';

  Widget _title(BuildContext context, double size) => Text(
    track?.title ?? 'Nada sonando',
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    // The headline is already large: it never scales past 1.3.
    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
    style: slushHeadline(size, height: 1.02, color: context.slush.ink),
  );

  Widget _artist(BuildContext context, {bool album = false}) =>
      ListenableBuilder(
        listenable: Listenable.merge([controller, controller.audio, ?jam]),
        builder: (context, _) {
          final t = track;
          final extra = album && t != null && (t.album ?? '').isNotEmpty
              ? ' · ${t.album}'
              : '';
          return ArtistText(
            t?.artist ?? '',
            onOpen: controller.openArtist,
            label: t == null
                ? 'Elige una canción de tu biblioteca'
                : '${playerArtistLine(controller, jam, t)}$extra',
            maxLines: 2,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: context.slush.ink,
            ),
          );
        },
      );

  /// Small label (Now playing, FLAC…): [fill] with [fg] text.
  Widget _tag(String label, Color fill, Color fg, {bool mono = false}) =>
      DecoratedBox(
        decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? slushMono(12, color: fg, letterSpacing: .4)
                : TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
          ),
        ),
      );

  Widget _chipFace(
    BuildContext context,
    String label,
    IconData icon,
    Color color,
  ) {
    final p = context.slush;
    final fg = color == p.paper ? p.ink : Slush.ink;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: slushTouch(context)),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: color,
          shape: StadiumBorder(side: p.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: fg),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: slushLabelStyle.copyWith(color: fg),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(
    BuildContext context,
    String label,
    IconData icon,
    Color color,
    VoidCallback? onTap, {
    String? tooltip,
    Key? key,
  }) => Tooltip(
    key: key,
    message: tooltip ?? label,
    child: SlushPressable(
      onTap: onTap,
      minSize: slushTouch(context),
      child: _chipFace(context, label, icon, color),
    ),
  );

  /// Like, EQ, Sleep, Jam (and the vinyl/cassette switch): coloured chips.
  List<Widget> _actions(BuildContext context, {bool labels = true}) {
    final c = controller;
    final p = context.slush;
    final t = track;
    final liked = t != null && c.favoriteIds.contains(t.id);
    final left = c.sleepRemaining;
    final j = jam;
    final inJam = j != null && j.service.connected;
    return [
      if (labels)
        _chip(
          context,
          liked ? 'En favoritos' : 'Me gusta',
          liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          Slush.pink,
          t == null ? null : () => c.toggleFavorite(t),
          tooltip: liked ? 'Quitar de favoritos' : 'Me gusta',
        ),
      _chip(
        context,
        'EQ',
        Icons.equalizer_rounded,
        p.paper,
        onSection == null ? null : () => onSection!(13),
        tooltip: 'Ecualizador',
      ),
      SlushSleepMenu(
        controller: c,
        builder: (_) => _chipFace(
          context,
          left == null ? 'Dormir' : '${(left.inSeconds / 60).ceil()} min',
          Icons.nightlight_round,
          Slush.yellow,
        ),
      ),
      _chip(
        context,
        inJam ? 'Jam · ${j.peopleCount}' : 'Jam',
        Icons.groups_rounded,
        Slush.mint,
        onSection == null ? null : () => onSection!(9),
        tooltip: 'Jam',
      ),
      _chip(
        context,
        '',
        cassette ? Icons.album_outlined : Icons.sd_card_outlined,
        p.paper,
        onToggleCassette,
        tooltip: cassette ? 'Ver vinilo' : 'Ver casete',
        key: const ValueKey('cassette-toggle'),
      ),
    ];
  }

  /// Cover with the record peeking from behind (cassette: just the piece).
  Widget _coverWithDisc(BuildContext context, double cover) {
    if (cassette) {
      // The cassette adds 8 + 48 px of transport under the body (width / 1.6):
      // do not exceed `cover`.
      final size = math.min(cover * 1.25, 1.6 * (cover - 56));
      return SizedBox(
        width: cover * 1.3,
        height: cover,
        child: Center(child: recordBuilder(size)),
      );
    }
    return SizedBox(
      width: cover * 1.3,
      height: cover,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: cover * .38,
            top: cover * .04,
            child: recordBuilder(cover * .92),
          ),
          SlushCover(
            track: track,
            side: cover,
            radius: SlushRadius.r32 - 4,
            shadow: true,
          ),
        ],
      ),
    );
  }

  Widget _heroInfo(BuildContext context, double titleSize) {
    final p = context.slush;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _tag('Ahora suena', p.ink, p.paper),
            _tag(_formatTag, Slush.lime, Slush.ink, mono: true),
            _tag(_source, p.paper, p.ink),
          ],
        ),
        const SizedBox(height: 12),
        _title(context, titleSize),
        const SizedBox(height: 8),
        _artist(context, album: true),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: _actions(context),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, controller.audio]),
    builder: (context, _) => compact ? _mobile(context) : _desktop(context),
  );

  Widget _desktop(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final p = context.slush;
      final dark = slushIsDark(context);
      final w = box.maxWidth;
      final margin = w < 700 ? 16.0 : 24.0;
      final inner = w - margin * 2 - 4;
      final cover = (inner * .3).clamp(150.0, 250.0);
      final stacked = inner < 600;
      final hero = DecoratedBox(
        decoration: ShapeDecoration(
          color: dark ? p.paper : Slush.lilacHero,
          shadows: p.shadows,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SlushRadius.r32),
            side: p.borderSoft,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: _coverWithDisc(context, cover)),
                    const SizedBox(height: 16),
                    _heroInfo(context, 32),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _coverWithDisc(context, cover),
                    const SizedBox(width: 24),
                    Expanded(child: _heroInfo(context, w >= 900 ? 44 : 36)),
                  ],
                ),
        ),
      );
      final transport = DecoratedBox(
        decoration: ShapeDecoration(
          color: p.paper,
          shadows: p.shadows,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SlushRadius.r32),
            side: p.borderSoft,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SlushProgressBar(controller: controller),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: SlushPlayerControls(controller: controller, jam: jam),
              ),
            ],
          ),
        ),
      );
      final lyrics = SlushLyricsCard(controller: controller);
      // Roomy height and normal text: lyrics absorb the rest. Otherwise the
      // screen scrolls (shortcut: fixed threshold, not measured).
      final fixed =
          box.maxHeight.isFinite &&
          box.maxHeight >= 720 &&
          !stacked &&
          MediaQuery.textScalerOf(context).scale(1) <= 1.3;
      // Room for hard shadows (3, 4) on the right and bottom.
      final pad = EdgeInsets.fromLTRB(margin, 8, margin + 4, 12);
      final body = fixed
          ? Padding(
              padding: pad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  hero,
                  const SizedBox(height: 16),
                  Expanded(child: lyrics),
                  const SizedBox(height: 16),
                  transport,
                ],
              ),
            )
          : SingleChildScrollView(
              padding: pad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  hero,
                  const SizedBox(height: 16),
                  SizedBox(height: 380, child: lyrics),
                  const SizedBox(height: 16),
                  transport,
                ],
              ),
            );
      return dark
          ? ColoredBox(
              color: slushScreenColor(
                AccentScope.of(context, controller.accentColor),
                dark: true,
              ),
              child: body,
            )
          : body;
    },
  );

  /// Queue sheet (handle, title and next up): opens the Queue screen.
  Widget _queuePeek(BuildContext context) {
    final p = context.slush;
    final c = controller;
    final i = c.queueIndex + 1;
    final next = i > 0 && i < c.queue.length ? c.queue[i] : null;
    return SlushPressable(
      onTap: onSection == null ? null : () => onSection!(5),
      elevation: SlushElevation.none,
      pressedScale: 1,
      radius: SlushRadius.r32,
      minSize: 56,
      semanticLabel: 'Cola de reproducción',
      child: DecoratedBox(
        key: const ValueKey('queue-peek'),
        decoration: ShapeDecoration(
          color: p.paper,
          shape: RoundedRectangleBorder(
            side: p.borderSoft,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(SlushRadius.r32),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: p.ink,
                    shape: const StadiumBorder(),
                  ),
                  child: const SizedBox(width: 44, height: 5),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    c.queue.isEmpty
                        ? 'Cola de reproducción'
                        : 'Cola de reproducción · ${c.queue.length}',
                    style: slushHeadline(18, color: p.ink),
                  ),
                  if (next != null)
                    Text(
                      'Sigue: ${next.title}',
                      key: const ValueKey('next-up-remaining'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.ink2,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mobile(BuildContext context) {
    final c = controller;
    final p = context.slush;
    final t = track;
    final liked = t != null && c.favoriteIds.contains(t.id);
    final bg = slushScreenColor(
      AccentScope.of(context, c.accentColor),
      dark: slushIsDark(context),
    );
    Widget circle(IconData icon, VoidCallback? onTap, String tip) =>
        SlushRoundButton(
          icon: icon,
          tooltip: tip,
          size: SlushControl.bar,
          onTap: onTap,
        );
    return ColoredBox(
      color: bg,
      child: SlushDotBackdrop(
        child: LayoutBuilder(
          builder: (context, box) {
            final margin = SlushSpacing.margin(box.maxWidth);
            final inner = math.min(box.maxWidth - margin * 2, 460.0);
            final cover =
                (box.maxHeight.isFinite
                        ? math.min(inner, box.maxHeight * .38)
                        : inner)
                    .clamp(200.0, 340.0);
            final body = Padding(
              padding: EdgeInsets.fromLTRB(margin, SlushSpacing.s12, margin, 0),
              child: Center(
                child: SizedBox(
                  width: inner,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          circle(
                            Icons.keyboard_arrow_down_rounded,
                            onBack ?? () => onSection?.call(0),
                            'Volver',
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  'REPRODUCIENDO DESDE',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: slushMono(
                                    11,
                                    color: p.ink,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                                Text(
                                  _source,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: p.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Builder(
                            builder: (b) => circle(
                              Icons.more_horiz_rounded,
                              t == null
                                  ? null
                                  : () {
                                      final box =
                                          b.findRenderObject() as RenderBox;
                                      showSongCard(
                                        context,
                                        c,
                                        t,
                                        box.localToGlobal(
                                          box.size.bottomLeft(Offset.zero),
                                        ),
                                      );
                                    },
                              'Más acciones',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: SlushSpacing.s12),
                      Center(
                        child: cassette
                            ? SizedBox(
                                width: cover,
                                height: cover,
                                child: Center(child: recordBuilder(cover)),
                              )
                            : SizedBox.square(
                                dimension: cover,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned.fill(
                                      child: SlushCover(
                                        track: t,
                                        side: cover,
                                        radius: SlushRadius.r32 - 4,
                                        shadow: true,
                                      ),
                                    ),
                                    Positioned(
                                      top: -8,
                                      right: -4,
                                      child: Transform.rotate(
                                        angle: .1,
                                        child: DecoratedBox(
                                          decoration: ShapeDecoration(
                                            color: Slush.lime,
                                            shadows: p.shadowsFor(
                                              SlushElevation.control,
                                            ),
                                            shape: StadiumBorder(
                                              side: p.border,
                                            ),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 4,
                                            ),
                                            child: Text(
                                              _formatTag,
                                              style: slushMono(
                                                13,
                                                color: Slush.ink,
                                                letterSpacing: .4,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      const SizedBox(height: SlushSpacing.s16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _title(context, 32),
                                const SizedBox(height: 2),
                                _artist(context),
                              ],
                            ),
                          ),
                          const SizedBox(width: SlushSpacing.s8),
                          SlushRoundButton(
                            icon: liked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            tooltip: liked ? 'Quitar de favoritos' : 'Me gusta',
                            fill: Slush.pink,
                            size: SlushControl.bar,
                            onTap: t == null ? null : () => c.toggleFavorite(t),
                          ),
                        ],
                      ),
                      const SizedBox(height: SlushSpacing.s8),
                      SlushLyricsCard(
                        controller: c,
                        snippet: true,
                        onTap: onSection == null ? null : () => onSection!(6),
                      ),
                      const SizedBox(height: SlushSpacing.s8),
                      SlushProgressBar(controller: c),
                      const SizedBox(height: SlushSpacing.s8),
                      SlushPlayerControls(
                        controller: c,
                        jam: jam,
                        mobile: true,
                      ),
                      const SizedBox(height: SlushSpacing.s16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: SlushSpacing.s8,
                        runSpacing: SlushSpacing.s8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ..._actions(context, labels: false),
                          _chip(
                            context,
                            '',
                            Icons.queue_music_rounded,
                            p.paper,
                            onSection == null ? null : () => onSection!(5),
                            tooltip: 'Cola de reproducción',
                          ),
                        ],
                      ),
                      const SizedBox(height: SlushSpacing.s16),
                    ],
                  ),
                ),
              ),
            );
            // No Spacer or intrinsics: on tall screens the queue sheet drops to
            // the bottom (spaceBetween); on short ones everything scrolls.
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: box.maxHeight.isFinite ? box.maxHeight : 0,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [body, _queuePeek(context)],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
