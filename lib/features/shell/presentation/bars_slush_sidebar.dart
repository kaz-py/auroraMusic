import 'package:flutter/material.dart';

import 'package:aurora_music/core/feature_flags.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_photo_menu.dart';
import 'package:aurora_music/features/studio/presentation/studio_navigation.dart';
import 'package:aurora_music/features/shell/presentation/bars_slush_sidebar_bits.dart';

/// Slush desktop sidebar.
/// Slush 2.0 sidebar: 272 px floating paper card with sticker logo, pill
/// navigation, a «Fidelidad & experiencia» colour mosaic, collections with
/// thumbnails and an engine-status footer.
Widget slushSidebar(StudioSidebar side, BuildContext context) {
  final p = context.slush;
  final scale = MediaQuery.textScalerOf(context).scale(1);
  String kbd(ShortcutId id, String fallback) =>
      side.shortcuts?.labelOf(id) ?? fallback;
  final c = side.controller;
  final path = c.downloadsDirectoryPath.replaceAll('\\', '/');
  return SizedBox(
    width: 272 + 16,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
      child: Container(
        key: const ValueKey('slush-sidebar'),
        decoration: ShapeDecoration(
          color: p.paper,
          shadows: p.shadows,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SlushRadius.r16),
            side: p.borderSoft,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Logo(),
                    const SizedBox(height: 12),
                    Semantics(
                      container: true,
                      label: 'Navegación principal',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _NavPill(
                            side,
                            0,
                            'Inicio',
                            Icons.home_outlined,
                            '',
                            tooltip: 'Inicio',
                          ),
                          _NavPill(
                            side,
                            1,
                            'Búsqueda',
                            Icons.search_rounded,
                            kbd(ShortcutId.search, 'Ctrl+2'),
                            tooltip: 'Buscar',
                          ),
                          _NavPill(
                            side,
                            8,
                            'DJ',
                            Icons.album_outlined,
                            '',
                            tooltip: 'DJ',
                          ),
                          _NavPill(
                            side,
                            12,
                            'Artistas',
                            Icons.mic_none_rounded,
                            '',
                            tooltip: 'Artistas',
                          ),
                          _NavPill(
                            side,
                            2,
                            'Biblioteca',
                            Icons.library_music_outlined,
                            kbd(ShortcutId.library, 'Ctrl+3'),
                            tooltip: 'Biblioteca',
                          ),
                          _NavPill(
                            side,
                            3,
                            'Descargas',
                            Icons.download_outlined,
                            kbd(ShortcutId.downloads, 'Ctrl+4'),
                            tooltip: 'Descargas locales',
                          ),
                          if (supabaseServicesEnabled)
                            _NavPill(
                              side,
                              14,
                              'Amigos',
                              Icons.people_outline,
                              side.friendsBadge > 0
                                  ? '${side.friendsBadge}'
                                  : '',
                              tooltip: 'Amigos',
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Tooltip(
                      message: c.downloadsDirectoryPath,
                      child: CustomPaint(
                        painter: SlushSidebarDashedPill(p.ink2),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.folder_open, size: 16, color: p.ink),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Música · $path',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _label(context, 'FIDELIDAD & EXPERIENCIA'),
                    _Mosaic(
                      scale: scale,
                      tiles: [
                        _Tile(
                          side,
                          4,
                          'Modo Vinilo',
                          Icons.album_outlined,
                          kbd(ShortcutId.vinyl, 'Ctrl+I'),
                          Slush.lime,
                        ),
                        _Tile(
                          side,
                          6,
                          'Letras dinámicas',
                          Icons.notes_rounded,
                          kbd(ShortcutId.lyrics, 'Ctrl+L'),
                          Slush.yellow,
                        ),
                        _Tile(
                          side,
                          13,
                          'Ecualizador',
                          Icons.equalizer_rounded,
                          'EQ',
                          Slush.lilacHero,
                        ),
                        _Tile(
                          side,
                          7,
                          'Modo Foco / Sueño',
                          Icons.nightlight_outlined,
                          'Zz',
                          Slush.pink,
                          active: false,
                        ),
                        _Tile(
                          side,
                          9,
                          'Jam',
                          Icons.groups_outlined,
                          '',
                          Slush.mint,
                        ),
                        _Tile(
                          side,
                          5,
                          'Cola de reproducción',
                          Icons.queue_music,
                          c.queue.isEmpty ? '' : '${c.queue.length}',
                          p.paper,
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: _labelText(context, 'ÁNIMOS & COLECCIONES'),
                          ),
                          if (side.onCreatePlaylist != null)
                            Tooltip(
                              message: 'Crear lista',
                              child: InkResponse(
                                radius: 22,
                                onTap: side.onCreatePlaylist,
                                child: const SizedBox.square(
                                  dimension: 44,
                                  child: Icon(Icons.add_rounded, size: 20),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (final playlist in c.playlists)
                      PlaylistPhotoMenu(
                        controller: c,
                        playlist: playlist,
                        child: SlushSidebarPlaylistRow(
                          controller: c,
                          playlist: playlist,
                          onTap: () => side.onPlaylist(playlist),
                        ),
                      ),
                    if (c.playlists.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Aún no hay colecciones',
                          style: TextStyle(fontSize: 12, color: p.ink2),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Row(
                children: [
                  Tooltip(
                    message: 'Ajustes',
                    child: SlushPressable(
                      onTap: () => side.onNavigate(7),
                      radius: SlushRadius.r12,
                      minSize: 48,
                      child: _face(
                        context,
                        color: p.paper,
                        radius: SlushRadius.r12,
                        child: SizedBox.square(
                          dimension: 48,
                          child: Icon(
                            Icons.tune_rounded,
                            size: 20,
                            color: p.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SlushSidebarEngineStatus(
                      buffering: c.audio.isBuffering,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Opaque control face (fill + 2 px outline).
Widget _face(
  BuildContext context, {
  required Color color,
  required double radius,
  required Widget child,
  bool border = true,
}) => DecoratedBox(
  decoration: ShapeDecoration(
    color: color,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border ? context.slush.border : BorderSide.none,
    ),
  ),
  child: child,
);

Widget _labelText(BuildContext context, String value) => Padding(
  padding: const EdgeInsets.only(left: 2),
  child: Text(
    value,
    style: slushMono(10.5, color: context.slush.ink2, letterSpacing: 1),
  ),
);

Widget _label(BuildContext context, String value) => Padding(
  padding: const EdgeInsets.only(top: 14, bottom: 8),
  child: _labelText(context, value),
);

/// Sticker logo tilted -6° + «Aurora» in Bricolage 800.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    return GestureDetector(
      onPanStart: (_) => WindowControls.invoke('drag'),
      onDoubleTap: () => WindowControls.invoke('maximize'),
      child: Semantics(
        label: 'Aurora',
        child: Row(
          children: [
            Transform.rotate(
              angle: -.105,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: Slush.violet,
                  shadows: p.shadowsFor(SlushElevation.control),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: p.border,
                  ),
                ),
                child: const SizedBox.square(
                  dimension: 44,
                  child: Icon(Icons.auto_awesome, size: 22, color: Slush.lime),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  'Aurora',
                  maxLines: 1,
                  style: slushHeadline(32, height: 1.1, color: p.ink),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shortcut `kbd`: thin outline and mono.
class _Kbd extends StatelessWidget {
  const _Kbd(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: color, width: 1.5),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      child: Text(
        label,
        maxLines: 1,
        style: slushMono(10, color: color, letterSpacing: 0),
      ),
    ),
  );
}

/// Navigation item (radius-12 sticker); active = violet, white text and a
/// hard shadow.
class _NavPill extends StatelessWidget {
  const _NavPill(
    this.side,
    this.index,
    this.label,
    this.icon,
    this.kbd, {
    required this.tooltip,
  });
  final StudioSidebar side;
  final int index;
  final String label, kbd, tooltip;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final active = side.selected == index;
    final fg = active ? Slush.onViolet : p.ink;
    final showKbd =
        kbd.isNotEmpty && MediaQuery.textScalerOf(context).scale(1) <= 1.5;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 3, 3),
      child: Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          selected: active,
          child: SlushPressable(
            onTap: () => side.onNavigate(index),
            elevation: active ? SlushElevation.control : SlushElevation.none,
            radius: SlushRadius.r12,
            minSize: 44,
            child: _face(
              context,
              color: active ? Slush.violet : p.paper,
              radius: SlushRadius.r12,
              border: active,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: fg),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (showKbd) _Kbd(kbd, active ? Slush.onViolet : p.ink2),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 2-column mosaic (1 column with very large text).
class _Mosaic extends StatelessWidget {
  const _Mosaic({required this.tiles, required this.scale});
  final List<Widget> tiles;
  final double scale;

  @override
  Widget build(BuildContext context) {
    if (scale > 1.5) return Column(children: tiles);
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[i]),
                Expanded(child: tiles[i + 1]),
              ],
            ),
          ),
      ],
    );
  }
}

/// Colour tile: icon + shortcut on top, label below; active = violet ring.
class _Tile extends StatelessWidget {
  const _Tile(
    this.side,
    this.index,
    this.label,
    this.icon,
    this.kbd,
    this.color, {
    this.active,
  });
  final StudioSidebar side;
  final int index;
  final String label, kbd;
  final IconData icon;
  final Color color;
  final bool? active;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final on = active ?? side.selected == index;
    final vivid = color != p.paper;
    final fg = vivid ? Slush.ink : p.ink;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SlushRadius.r12 + 4),
          border: on ? Border.all(color: p.violetAccent, width: 3) : null,
        ),
        child: Padding(
          padding: EdgeInsets.all(on ? 2 : 0),
          child: Semantics(
            button: true,
            selected: on,
            label: label,
            child: SlushPressable(
              onTap: () => side.onNavigate(index),
              radius: SlushRadius.r12,
              minSize: 54,
              child: _face(
                context,
                color: color,
                radius: SlushRadius.r12,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 18, color: fg),
                          const Spacer(),
                          if (kbd.isNotEmpty)
                            Flexible(
                              child: Text(
                                kbd,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: slushMono(
                                  9.5,
                                  color: fg,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontSize: 12.5,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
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
