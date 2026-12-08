import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/features/studio/presentation/themes/slush/slush_eq_queue_style.dart';
import 'package:aurora_music/features/queue/presentation/themes/slush/slush_queue_card.dart';

/// Slush Queue and Equalizer screens. With [queueFirst] the queue is the main
/// content (full-height list, single vertical scroll) and the EQ sits beside it
/// when wide; without it, the EQ leads. When narrow each view takes its own
/// tab: Queue or Equalizer.
class SlushEqQueue extends StatefulWidget {
  const SlushEqQueue({
    super.key,
    required this.controller,
    required this.onNavigate,
    this.queueFirst = false,
  });
  final AppController controller;
  final ValueChanged<int> onNavigate;
  final bool queueFirst;
  @override
  State<SlushEqQueue> createState() => _SlushEqQueueState();
}

class _SlushEqQueueState extends State<SlushEqQueue> {
  int? _sleepChoice; // minutes; -1 = end of track

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ColoredBox(
      color: context.slush.screen,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = Breakpoints.isWide(box.maxWidth);
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final big = scale > 1.3;
          final eq = EqualizerPanel(controller: c, slushBoard: true);
          final queue = SlushQueueCard(
            controller: c,
            onSearch: () => widget.onNavigate(1),
            fill: wide || widget.queueFirst,
          );
          if (widget.queueFirst && !wide) {
            final pad = SlushSpacing.margin(box.maxWidth);
            // With large text the shell chrome leaves the list a tiny gap:
            // the whole panel scrolls and the queue keeps its height.
            if (big) {
              return SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _top(c),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: math.max(520.0, box.maxHeight),
                      child: queue,
                    ),
                  ],
                ),
              );
            }
            return Padding(
              padding: EdgeInsets.all(pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _top(c),
                  const SizedBox(height: 20),
                  Expanded(child: queue),
                ],
              ),
            );
          }
          final side = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide) ...[Expanded(child: queue), const SizedBox(height: 16)],
              _timer(c),
            ],
          );
          return SingleChildScrollView(
            padding: EdgeInsets.all(SlushSpacing.margin(box.maxWidth)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _top(c),
                const SizedBox(height: 20),
                if (wide)
                  SizedBox(
                    height: math.max(
                      560.0 * (big ? scale : 1),
                      box.maxHeight - 140,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.queueFirst) ...[
                          Expanded(flex: 11, child: side),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 9,
                            child: SingleChildScrollView(child: eq),
                          ),
                        ] else ...[
                          Expanded(
                            flex: 11,
                            child: SingleChildScrollView(child: eq),
                          ),
                          const SizedBox(width: 24),
                          Expanded(flex: 8, child: side),
                        ],
                      ],
                    ),
                  )
                else ...[
                  eq,
                  const SizedBox(height: 20),
                  side,
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _pill(String t, VoidCallback f, {IconData? icon}) => slushPillButton(
    context,
    onTap: f,
    fill: context.slush.paper,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: context.slush.ink),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: context.slush.ink,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _top(AppController c) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final left = c.sleepRemaining;
      final current = widget.queueFirst ? 5 : 13;
      final items = <Widget>[
        _pill('VOLVER', () => widget.onNavigate(0), icon: Icons.arrow_back),
        DecoratedBox(
          decoration: slushCardDecoration(
            context,
            null,
            SlushRadius.pill,
            true,
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            // On phones the four tabs do not fit: they scroll.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (label, idx) in [
                    ('VINILO', 4),
                    ('LETRAS', 6),
                    ('ECUALIZADOR', 13),
                    ('COLA', 5),
                  ])
                    _tab(label, idx == current, () => widget.onNavigate(idx)),
                ],
              ),
            ),
          ),
        ),
        _pill(
          left == null ? 'ZZ · OFF' : 'ZZ · ${left.inMinutes + 1} MIN',
          () => setState(() {
            c.setSleepTimer(null);
            _sleepChoice = null;
          }),
          icon: Icons.bedtime_outlined,
        ),
      ];
      // With large text three rows of pills eat the height: a single row that
      // scrolls horizontally.
      if (MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                items[i],
              ],
            ],
          ),
        );
      }
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 10,
        spacing: 12,
        children: items,
      );
    },
  );

  Widget _tab(String t, bool on, VoidCallback f) => slushPillButton(
    context,
    onTap: f,
    fill: on ? context.slush.ink : Colors.transparent,
    outline: false,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: Text(
      t,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: on ? context.slush.paper : context.slush.ink,
      ),
    ),
  );

  Widget _timer(AppController c) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final active = c.sleepRemaining != null ? _sleepChoice : null;
      Widget chip(String t, int v) {
        final on = active == v;
        return slushPillButton(
          context,
          onTap: () {
            if (on) {
              c.setSleepTimer(null);
              setState(() => _sleepChoice = null);
              return;
            }
            if (v < 0) {
              c.setSleepAtTrackEnd();
            } else {
              c.setSleepTimer(Duration(minutes: v));
            }
            setState(() => _sleepChoice = v);
          },
          fill: on ? context.slush.ink : context.slush.paper,
          child: Text(
            t,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: on ? context.slush.paper : context.slush.ink,
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.only(bottom: 44, right: 20),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: slushCardDecoration(context, Slush.pink),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('ZZ', style: slushHeadline(40, color: Slush.ink)),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Temporizador de apagado',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Slush.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      chip('15', 15),
                      chip('30', 30),
                      chip('45', 45),
                      chip('60', 60),
                      chip('FIN DE CANCIÓN', -1),
                    ],
                  ),
                ],
              ),
            ),
            const Positioned(
              right: -14,
              bottom: -44,
              child: SlushSticker('BOOM', size: 84),
            ),
          ],
        ),
      );
    },
  );
}
