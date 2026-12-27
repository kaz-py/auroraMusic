/// Track information block of the Modern desktop player: signal chips, the
/// big title, artist, album and the like / add-to-list / more actions.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Title size of the desktop player (68 px on the board).
const double kModernPlayerTitleSize = 68;

/// Height of the outlined action buttons.
const double _kButtonHeight = 44;

class ModernPlayerInfo extends StatelessWidget {
  const ModernPlayerInfo({
    super.key,
    required this.controller,
    required this.track,
    this.followButton,
    this.titleSize = kModernPlayerTitleSize,
  });

  final double titleSize;

  final AppController controller;
  final Track? track;

  /// Follow button for the primary artist, already built by the page.
  final Widget? followButton;

  @override
  Widget build(BuildContext context) {
    final p = Cristal.of(context);
    final t = track;
    final album = t?.album?.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (t != null) _chips(t),
        if (t != null) const SizedBox(height: 12),
        Text(
          t?.title ?? 'Nada sonando',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Cristal.ui(
            titleSize,
            weight: 800,
            color: p.text,
            tracking: -.04,
            height: .98,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            MouseRegion(
              cursor: t == null ? MouseCursor.defer : SystemMouseCursors.click,
              child: GestureDetector(
                onTap: t == null ? null : () => controller.openArtist(t.artist),
                child: Text(
                  t?.artist ?? 'Elige una canción de tu biblioteca',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Cristal.ui(
                    20,
                    weight: 600,
                    color: p.text,
                    height: 1.3,
                  ),
                ),
              ),
            ),
            if (followButton != null && t != null) followButton!,
          ],
        ),
        if (album.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            album,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(15, weight: 500, color: p.text2, height: 1.35),
          ),
        ],
        if (t != null) ...[const SizedBox(height: 20), _actions(context, t)],
      ],
    );
  }

  Widget _chips(Track t) {
    final album = t.album?.trim() ?? '';
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        ModernSignalChip(label: modernFormatLabel(t)),
        if (t.localPath == null) _PlainChip(label: 'YouTube'),
        if (album.isNotEmpty) _PlainChip(label: 'Desde $album'),
      ],
    );
  }

  Widget _actions(BuildContext context, Track t) {
    final p = Cristal.of(context);
    final fav = controller.favoriteIds.contains(t.id);
    final addToList = TrackActionsScope.maybeOf(context)?.addToPlaylist;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _PillButton(
          label: fav ? 'Te gusta' : 'Añadir a favoritos',
          icon: fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: fav ? p.like : p.text,
          onTap: () => controller.toggleFavorite(t),
        ),
        if (addToList != null)
          _PillButton(
            label: 'Añadir a una lista',
            icon: Icons.add_rounded,
            color: p.text,
            onTap: () => addToList(t),
          ),
        Builder(
          builder: (menu) => IconButton(
            tooltip: 'Más opciones: enviar a un amigo, ver artista, descargar',
            color: p.text2,
            onPressed: () {
              final box = menu.findRenderObject() as RenderBox;
              TrackActions(
                menu,
                controller,
              ).showAt(box.localToGlobal(Offset.zero), t);
            },
            icon: const Icon(Icons.more_horiz_rounded, size: 22),
          ),
        ),
      ],
    );
  }
}

/// Outlined mono chip («YouTube», «Desde …»): text and thin border only.
class _PlainChip extends StatelessWidget {
  const _PlainChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Cristal.mono(11.5, color: c.text2, tracking: 0),
        ),
      ),
    );
  }
}

/// 44 px pill with a thin border and no fill.
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Material(
      color: Colors.transparent,
      shape: StadiumBorder(side: BorderSide(color: c.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: _kButtonHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 8),
                Text(label, style: Cristal.ui(15, weight: 700, color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
