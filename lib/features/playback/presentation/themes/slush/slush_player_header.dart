import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_style.dart';

/// VINYL / LYRICS / EQUALIZER / QUEUE tab pill.
class SlushPlayerTabs extends StatelessWidget {
  const SlushPlayerTabs({
    super.key,
    required this.current,
    required this.onSection,
    this.short = false,
  });
  final int current;
  final ValueChanged<int> onSection;

  /// Mobile: «EQ» instead of «ECUALIZADOR».
  final bool short;

  static const _items = [
    (4, 'Vinilo', 'Vinilo'),
    (6, 'Letras', 'Letras'),
    (13, 'Ecualizador', 'EQ'),
    (5, 'Cola', 'Cola'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final reduce = SlushMotion.reduce(context);
    final minHeight = slushTouch(context);
    // Labels never scale past 1.3; if they still do not fit, the pill shrinks.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: p.paper,
            shape: StadiumBorder(side: p.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (section, long, shortName) in _items)
                  Semantics(
                    button: true,
                    selected: current == section,
                    label: long,
                    child: AnimatedContainer(
                      duration: reduce ? Duration.zero : SlushMotion.select,
                      curve: SlushMotion.easeOut,
                      decoration: ShapeDecoration(
                        color: current == section
                            ? Slush.mint
                            : Colors.transparent,
                        shape: const StadiumBorder(),
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => onSection(section),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              // Mobile: the tap area takes the whole minimum
                              // target (the pill grows by the 6 px margin).
                              minHeight: short ? minHeight : minHeight - 6,
                              minWidth: minHeight,
                            ),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: short ? 10 : 16,
                                vertical: 8,
                              ),
                              child: Center(
                                widthFactor: 1,
                                child: Text(
                                  (short ? shortName : long).toUpperCase(),
                                  style: slushLabelStyle.copyWith(
                                    color: current == section
                                        ? Slush.ink
                                        : p.ink,
                                  ),
                                ),
                              ),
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
      ),
    );
  }
}

/// Header for the player screens other than Vinyl (Lyrics, EQ, Queue): BACK,
/// tabs and sleep chip.
class SlushPlayerHeader extends StatelessWidget {
  const SlushPlayerHeader({
    super.key,
    required this.controller,
    required this.current,
    required this.onSection,
  });
  final AppController controller;
  final int current;
  final ValueChanged<int> onSection;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final tabs = SlushPlayerTabs(
      current: current,
      onSection: onSection,
      short: compact,
    );
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Center(child: tabs),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Row(
        children: [
          _BackPill(onTap: () => onSection(0)),
          Expanded(child: Center(child: tabs)),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => _SleepChip(controller: controller),
          ),
        ],
      ),
    );
  }
}

class _BackPill extends StatelessWidget {
  const _BackPill({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SlushPressable(
    onTap: onTap,
    minSize: slushTouch(context),
    child: Material(
      color: context.slush.paper,
      shape: StadiumBorder(side: context.slush.border),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_back_rounded, size: 16, color: context.slush.ink),
            const SizedBox(width: 6),
            Text('VOLVER', style: slushInkLabel(context)),
          ],
        ),
      ),
    ),
  );
}

/// Sleep timer menu; [builder] receives «ZZ · 28 MIN» or «ZZ».
class SlushSleepMenu extends StatelessWidget {
  const SlushSleepMenu({
    super.key,
    required this.controller,
    required this.builder,
  });
  final AppController controller;
  final Widget Function(String label) builder;

  @override
  Widget build(BuildContext context) {
    final left = controller.sleepRemaining;
    final label = left == null
        ? 'ZZ'
        : 'ZZ · ${(left.inSeconds / 60).ceil()} MIN';
    return PopupMenuButton<int>(
      tooltip: 'Temporizador de sueño',
      onSelected: (m) =>
          controller.setSleepTimer(m == 0 ? null : Duration(minutes: m)),
      itemBuilder: (_) => [
        for (final m in const [15, 30, 45, 60])
          PopupMenuItem(value: m, child: Text('$m minutos')),
        if (left != null)
          const PopupMenuItem(value: 0, child: Text('Desactivar')),
      ],
      child: builder(label),
    );
  }
}

class _SleepChip extends StatelessWidget {
  const _SleepChip({required this.controller});
  final AppController controller;
  @override
  Widget build(BuildContext context) => SlushSleepMenu(
    controller: controller,
    builder: (label) => ConstrainedBox(
      constraints: BoxConstraints(minHeight: slushTouch(context)),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: Slush.lilac,
          shape: StadiumBorder(side: context.slush.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.nightlight_round, size: 16, color: Slush.ink),
              const SizedBox(width: 6),
              Text(label, style: slushLabelStyle),
            ],
          ),
        ),
      ),
    ),
  );
}
