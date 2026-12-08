import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/features/home/presentation/themes/slush/slush_home_dj_card.dart';
import 'package:aurora_music/features/home/presentation/themes/slush/slush_home_moods.dart';
import 'package:aurora_music/features/home/presentation/themes/slush/slush_home_now_card.dart';
import 'package:aurora_music/features/home/presentation/themes/slush/slush_home_widgets.dart';

/// Slush desktop Home: greeting, lilac «Seguir escuchando» card, yellow
/// «DJ personal» card and «Para ti esta noche» with mood chips.
class SlushHome extends StatefulWidget {
  const SlushHome({
    super.key,
    required this.controller,
    required this.onSearch,
    this.onSearchQuery,
  });
  final AppController controller;
  final VoidCallback onSearch;

  /// Opens search with a query (View album); without it, search opens empty.
  final ValueChanged<String>? onSearchQuery;

  @override
  State<SlushHome> createState() => _SlushHomeState();
}

class _SlushHomeState extends State<SlushHome> {
  int _mood = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = context.slush;
    final mix = c.recommendations.map((r) => r.track).toList();
    final pool = mix.isNotEmpty
        ? mix
        : c.tracks.where((t) => !t.isPendingSpotifyMatch).toList();
    final shown = slushMoodTracks(pool, _mood).take(12).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final side = w >= 860;
        final base = ((w - 80) / 5.1).clamp(140.0, 240.0);
        final now = SlushHomeNowCard(
          controller: c,
          pool: pool,
          onSearch: widget.onSearch,
          onSearchQuery: widget.onSearchQuery,
          innerWidth: (side ? (w - SlushSpacing.s24) * 3 / 5 : w) - 48,
        );
        final dj = SlushDjCard(controller: c, count: pool.length);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                slushGreeting(c),
                style: slushHeadline(w >= 900 ? 50 : 40, color: p.ink),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              slushHomeSubtitle(),
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: p.ink2,
              ),
            ),
            const SizedBox(height: SlushSpacing.s24),
            if (side)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: now),
                    const SizedBox(width: SlushSpacing.s24),
                    Expanded(flex: 2, child: dj),
                  ],
                ),
              )
            else ...[
              now,
              const SizedBox(height: SlushSpacing.s24),
              dj,
            ],
            const SizedBox(height: SlushSpacing.s32),
            Wrap(
              spacing: SlushSpacing.s24,
              runSpacing: SlushSpacing.s12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Para ti esta noche',
                  style: slushHeadline(28, color: p.ink),
                ),
                SlushMoodChips(
                  selected: _mood,
                  onSelected: (i) => setState(() => _mood = i),
                ),
              ],
            ),
            const SizedBox(height: SlushSpacing.s16),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  c.tracks.isEmpty
                      ? 'Añade canciones reproducibles y aparecerán recomendaciones aquí.'
                      : 'Ninguna pista encaja con este ánimo todavía.',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.only(top: 10, right: 12, bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, t) in shown.indexed) ...[
                      if (i > 0) const SizedBox(width: 20),
                      SlushCoverTile(
                        track: t,
                        width: i == 0 ? base * 1.12 : base,
                        angle: i == 0 ? 0 : (i.isOdd ? -.035 : .035),
                        onTap: () => c.playTrack(t, context: shown),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
