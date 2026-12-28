import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/widgets/artist_text.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';
import 'package:aurora_music/features/studio/presentation/themes/slush/slush_eq_queue_style.dart';

class SlushQueueCard extends StatefulWidget {
  const SlushQueueCard({
    super.key,
    required this.controller,
    required this.onSearch,
    this.fill = false,
  });
  final AppController controller;
  final VoidCallback onSearch;

  /// Fills the available height (desktop) instead of shrinking.
  final bool fill;

  @override
  State<SlushQueueCard> createState() => _QueueCardState();
}

class _QueueCardState extends State<SlushQueueCard> {
  /// Average row height: only estimates where an unbuilt row sits.
  static const _rowExtent = 60.0;

  final _scroll = ScrollController();
  final _currentKey = GlobalKey();
  String? _sig;

  /// The list follows the song while the user does not scroll away by hand.
  bool _follow = true;
  bool _endPending = false;
  bool _syncQueued = false;

  /// Where the current row sits relative to the viewport: -1 above, 1 below.
  int _away = 0;
  bool _showPlayed = false;

  /// Played rows hidden above (they shift the list indices).
  int _hidden = 0;

  AppController get _c => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static String _kind(Track t) =>
      t.isLocal ? (t.pageUrl != null ? 'DESCARGADA' : 'LOCAL') : 'YOUTUBE';
  static String _time(Duration v) =>
      '${v.inMinutes}:${(v.inSeconds % 60).toString().padLeft(2, '0')}';
  static String _left(Duration v) {
    final m = (v.inSeconds / 60).ceil();
    return m >= 60
        ? '${m ~/ 60} H ${(m % 60).toString().padLeft(2, '0')} MIN'
        : '$m MIN';
  }

  /// Live summary: how many remain and how long is left (the rest of the
  /// current track plus what follows). In shuffle, chance decides the order.
  String _summary(bool ordered) {
    final c = _c;
    final q = c.queue;
    if (q.isEmpty) return '';
    if (c.shuffle) return 'ALEATORIO · ${q.length} EN COLA';
    if (!ordered) return '${q.length} EN COLA';
    final rest = q.skip(c.queueIndex + 1).toList();
    var left = c.queue[c.queueIndex].duration - c.audio.position;
    if (left.isNegative) left = Duration.zero;
    var unknown = false;
    for (final t in rest) {
      left += t.duration;
      unknown |= t.duration == Duration.zero;
    }
    return '${rest.length} A CONTINUACIÓN · ${_left(left)}${unknown ? '+' : ''} RESTANTES';
  }

  // --- scroll ---------------------------------------------------------------

  RenderAbstractViewport? _viewportOf(RenderObject? ro) =>
      ro == null ? null : RenderAbstractViewport.maybeOf(ro);

  /// 0 = the current row is fully visible; -1 = above; 1 = below.
  int _awayDirection() {
    if (!_scroll.hasClients || _c.currentTrack == null) return 0;
    final p = _scroll.position;
    final ro = _currentKey.currentContext?.findRenderObject();
    final vp = _viewportOf(ro);
    if (ro == null || vp == null) {
      return (_c.queueIndex - _hidden) * _rowExtent < p.pixels ? -1 : 1;
    }
    double at(double a) => vp
        .getOffsetToReveal(ro, a)
        .offset
        .clamp(p.minScrollExtent, p.maxScrollExtent);
    if (p.pixels > at(0) + 1) return -1;
    if (p.pixels < at(1) - 1) return 1;
    return 0;
  }

  void _setAway(int d) {
    if (d != _away && mounted) setState(() => _away = d);
  }

  /// Brings the current row into view (does nothing if already visible).
  void _reveal({bool animate = true, int retry = 1}) {
    if (!mounted || !_scroll.hasClients) return;
    if (_awayDirection() == 0) return _setAway(0);
    final p = _scroll.position;
    final ro = _currentKey.currentContext?.findRenderObject();
    final vp = _viewportOf(ro);
    final built = ro != null && vp != null;
    final target =
        (built
                ? vp.getOffsetToReveal(ro, .3).offset
                : (_c.queueIndex - _hidden) * _rowExtent -
                      p.viewportDimension * .3)
            .clamp(p.minScrollExtent, p.maxScrollExtent);
    _setAway(0);
    if (animate && built && !_c.reducedMotion && !SlushMotion.reduce(context)) {
      _scroll.animateTo(
        target,
        duration: SlushMotion.sheetIn,
        curve: SlushMotion.easeOut,
      );
    } else {
      _scroll.jumpTo(target);
    }
    // Without a built row this was only an estimate: refine it once it exists.
    if (!built && retry > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _reveal(animate: animate, retry: retry - 1),
      );
    }
  }

  void _onChange(String sig) {
    if (sig == _sig) return;
    final first = _sig == null;
    _sig = sig;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_follow) {
        _reveal(animate: !first);
      } else {
        _setAway(_awayDirection());
      }
    });
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    // Only user gestures or the wheel are «UserScroll»: animateTo is not.
    if (n is UserScrollNotification && n.direction != ScrollDirection.idle) {
      _follow = false;
    }
    if (n is ScrollEndNotification) _endPending = true;
    if ((n is ScrollUpdateNotification || n is ScrollEndNotification) &&
        !_syncQueued) {
      _syncQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncQueued = false;
        if (!mounted) return;
        final d = _awayDirection();
        // Releasing with the current row visible makes the list follow again.
        if (_endPending && d == 0) _follow = true;
        _endPending = false;
        _setAway(d);
      });
    }
    return false;
  }

  void _goCurrent() {
    _follow = true;
    _reveal();
  }

  // --- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = _c;
      final q = c.queue;
      final cur = c.queueIndex;
      // With a real order (no shuffle) played rows are split off and dimmed.
      final ordered = !c.shuffle && cur >= 0 && cur < q.length;
      final played = ordered ? cur : 0;
      _hidden = ordered && !_showPlayed ? played : 0;
      _onChange('$cur:${c.currentTrack?.id}:${q.length}:$_hidden');
      final count = q.length - _hidden;
      final platform = Theme.of(context).platform;
      // On mobile dragging a row scrolls: reordering needs a long press.
      final desktop = const {
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }.contains(platform);
      Widget itemBuilder(BuildContext context, int i) => _row(
        context,
        q[i + _hidden],
        i + _hidden,
        played: played,
        ordered: ordered,
        desktop: desktop,
      );
      Future<void> reorder(int o, int n) =>
          c.reorderQueue(o + _hidden, n + _hidden);
      final list = NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ReorderableListView.builder(
          proxyDecorator: (child, _, _) => Material(
            type: MaterialType.transparency,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  bottom: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(SlushRadius.r16),
                      boxShadow: context.slush.shadowsFor(SlushElevation.card),
                    ),
                  ),
                ),
                child,
              ],
            ),
          ),
          scrollController: _scroll,
          shrinkWrap: !widget.fill,
          buildDefaultDragHandles: false,
          itemCount: count,
          onReorder: reorder,
          itemBuilder: itemBuilder,
        ),
      );
      final stack = Stack(
        children: [
          list,
          if (_away != 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Center(child: _goPill(context)),
            ),
        ],
      );
      final summary = _summary(ordered);
      return LayoutBuilder(
        builder: (context, box) {
          // With little height (mobile with mini player + bar) the header
          // compacts and the list, the only scroll, absorbs the rest.
          final compact =
              widget.fill && box.hasBoundedHeight && box.maxHeight < 340;
          final gap = compact ? 4.0 : 10.0;
          return Container(
            padding: EdgeInsets.all(compact ? 10 : 16),
            decoration: slushCardDecoration(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'COLA',
                          style: slushHeadline(
                            compact ? 32 : 52,
                            height: 1,
                            color: context.slush.ink,
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: c.shuffle
                          ? 'Desactivar aleatorio'
                          : 'Activar aleatorio',
                      child: SlushPressable(
                        elevation: SlushElevation.none,
                        onTap: () => c.setShuffle(!c.shuffle),
                        child: SlushPill(
                          c.shuffle ? 'Aleatorio activo' : 'Aleatorio',
                          color: c.shuffle ? Slush.mint : context.slush.paper,
                        ),
                      ),
                    ),
                  ],
                ),
                if (summary.isNotEmpty && !compact)
                  Padding(
                    padding: EdgeInsets.only(top: compact ? 2 : 6),
                    child: Text(
                      summary,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .6,
                        color: context.slush.ink,
                      ),
                    ),
                  ),
                SizedBox(height: gap),
                if (q.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No hay canciones en la cola')),
                  )
                else if (widget.fill)
                  Expanded(child: stack)
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: stack,
                  ),
                if (widget.fill && q.isEmpty) const Spacer(),
                SizedBox(height: gap),
                OutlinedButton.icon(
                  onPressed: widget.onSearch,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text(
                    'REPRODUCIR A CONTINUACIÓN…',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  Widget _goPill(BuildContext context) => SlushPressable(
    onTap: _goCurrent,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: slushMinHeight(context)),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: Slush.yellow,
          shape: StadiumBorder(side: context.slush.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Center(
            widthFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _away < 0 ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 16,
                  color: Slush.ink,
                ),
                const SizedBox(width: 6),
                const Flexible(
                  child: Text(
                    'IR A LA ACTUAL',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Slush.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _caption(BuildContext context, String text, {VoidCallback? onTap}) =>
      InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: onTap == null ? 0 : SlushControl.touch,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: context.slush.ink,
                    ),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(
                    _showPlayed ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: context.slush.ink,
                  ),
                ],
              ],
            ),
          ),
        ),
      );

  Widget _row(
    BuildContext context,
    Track t,
    int i, {
    required int played,
    required bool ordered,
    required bool desktop,
  }) {
    final c = _c;
    final active = i == c.queueIndex;
    final dim = ordered && i < c.queueIndex;
    // Over lilac the content uses fixed ink (also in dark mode), with a light
    // theme for icons and menus.
    final Widget Function(BuildContext, Widget) wrap = active
        ? slushOnVivid
        : (_, w) => w;
    final extras = [
      (label: 'Quitar de la cola', run: () => c.removeFromQueue(i)),
    ];
    final String? caption = !ordered
        ? null
        : i == c.queueIndex + 1
        ? 'A CONTINUACIÓN'
        : null;
    final togglePlayed = ordered && played > 0 && i == _hidden;
    final body = TrackActionsRegion(
      controller: c,
      track: t,
      extras: extras,
      builder: (context, _) => Padding(
        key: active ? _currentKey : null,
        // Right and bottom: room for the current row's hard shadow.
        padding: const EdgeInsets.only(right: 4, bottom: 8),
        child: Opacity(
          opacity: dim ? .7 : 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: active ? Slush.lime : context.slush.paper,
              borderRadius: BorderRadius.circular(SlushRadius.r16),
              border: Border.fromBorderSide(
                active ? context.slush.border : context.slush.borderSoft,
              ),
              boxShadow: active
                  ? context.slush.shadowsFor(SlushElevation.card)
                  : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(SlushRadius.r16),
                onTap: () {
                  _follow = true;
                  c.playQueueAt(i);
                },
                child: wrap(
                  context,
                  Builder(
                    builder: (context) => Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 20,
                            child: active
                                ? const Center(
                                    child: Icon(
                                      Icons.graphic_eq_rounded,
                                      size: 18,
                                      color: Slush.ink,
                                    ),
                                  )
                                : Text(
                                    '${i + 1}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                          ),
                          Artwork(track: t, size: 42, radius: 12),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                ArtistText(
                                  t.artist,
                                  onOpen: c.openArtist,
                                  inline: true,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          // With large text the row does not fit on a phone:
                          // the active one is distinguished by colour.
                          if (MediaQuery.textScalerOf(context).scale(1) <=
                              1.3) ...[
                            if (active)
                              const SlushPill('Sonando', color: Slush.violet)
                            else
                              SlushPill(_kind(t), color: context.slush.paper),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            _time(t.duration),
                            style: const TextStyle(
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TrackMenuButton(
                            controller: c,
                            track: t,
                            extras: extras,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final child = caption == null && !togglePlayed
        ? body
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (togglePlayed)
                _caption(
                  context,
                  'ESCUCHADAS · $played',
                  onTap: () => setState(() => _showPlayed = !_showPlayed),
                ),
              ?(caption == null ? null : _caption(context, caption)),
              body,
            ],
          );
    final key = ValueKey('$i:${t.id}');
    return desktop
        ? ReorderableDragStartListener(
            key: key,
            index: i - _hidden,
            child: child,
          )
        : ReorderableDelayedDragStartListener(
            key: key,
            index: i - _hidden,
            child: child,
          );
  }
}
