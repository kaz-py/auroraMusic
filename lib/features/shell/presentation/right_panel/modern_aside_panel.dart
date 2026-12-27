/// Dueño: tema Modern.
///
/// Panel derecho del reproductor (escritorio ancho): pestañas Cola / Ahora
/// suena / Letras, cola con los gestos de siempre (tocar, arrastrar para
/// reordenar, menú y clic derecho para quitar) y botones de Jam y sueño.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_glyph.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_player_parts.dart';
import 'package:aurora_music/features/shell/presentation/shell_chrome.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Board width of the panel and its right page margin.
const double _width = 400;
const double _right = 48;

class ModernAside extends StatefulWidget {
  const ModernAside({super.key, required this.scope});

  final ShellScope scope;

  @override
  State<ModernAside> createState() => _ModernAsideState();
}

class _ModernAsideState extends State<ModernAside> {
  int _tab = 0;

  ShellScope get scope => widget.scope;
  AppController get c => scope.controller;

  @override
  Widget build(BuildContext context) {
    final p = Cristal.of(context);
    return SizedBox(
      width: _width + _right,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 24, _right, 12),
        child: ListenableBuilder(
          listenable: Listenable.merge([c, if (scope.jam != null) scope.jam!]),
          builder: (context, _) => ModernGlass(
            radius: 28,
            clip: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
                  child: _header(p),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _body(context, p),
                  ),
                ),
                Container(height: 1, color: p.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: _footer(context, p),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- Pestañas -----------------------------------------------------------

  Widget _header(Cristal p) => Row(
    children: [
      Expanded(child: _tabs(p)),
      if (scope.onToggleAside case final hide?) ...[
        const SizedBox(width: 8),
        IconButton(
          tooltip:
              'Ocultar panel (${scope.shortcuts.labelOf(ShortcutId.toggleAside)})',
          onPressed: hide,
          icon: ModernGlyph(ModernGlyphs.panel, color: p.text2),
        ),
      ],
    ],
  );

  Widget _tabs(Cristal p) {
    const names = ['Cola', 'Ahora suena', 'Letras'];
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Row(
          children: [
            for (var i = 0; i < names.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _tab == i,
                  label: names[i],
                  excludeSemantics: true,
                  child: Material(
                    color: Colors.transparent,
                    shape: StadiumBorder(
                      side: _tab == i
                          ? BorderSide(color: p.accent)
                          : BorderSide.none,
                    ),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => setState(() => _tab = i),
                      child: SizedBox(
                        height: 36,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                names[i],
                                maxLines: 1,
                                style: Cristal.ui(
                                  14,
                                  color: _tab == i ? p.accentStrong : p.text2,
                                ),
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
    );
  }

  Widget _body(BuildContext context, Cristal p) => switch (_tab) {
    0 => _queue(context, p),
    1 => _nowPlaying(context, p),
    _ => ModernLyricsPreview(
      controller: c,
      activeSize: 24,
      restSize: 19,
      onOpen: () => scope.onNavigate(6),
      empty: Center(
        child: Text(
          'No hay letra para esta pista.',
          textAlign: TextAlign.center,
          style: Cristal.ui(14, weight: 500, color: p.text3),
        ),
      ),
    ),
  };

  // ---- Cola ---------------------------------------------------------------

  Widget _queue(BuildContext context, Cristal p) {
    final session = scope.jam?.service;
    final shared = session?.connected == true
        ? session!.queue
              .where((e) => e.id != scope.jam!.bridge.currentEntryId)
              .toList()
        : null;
    final start = c.queueIndex < 0 ? 0 : c.queueIndex + 1;
    final upcoming = c.queue.skip(start).toList();
    final current = c.currentTrack;
    Widget caption(String text, EdgeInsets padding) => Padding(
      padding: padding,
      child: Text(text, style: Cristal.ui(13, weight: 500, color: p.text2)),
    );
    final empty = Center(
      child: Text(
        'La cola está vacía',
        style: Cristal.ui(14, weight: 500, color: p.text3),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shared == null && current != null) ...[
          caption('Sonando', const EdgeInsets.fromLTRB(8, 4, 8, 8)),
          _Row(
            track: current,
            current: true,
            onTap: () => c.playQueueAt(c.queueIndex),
          ),
        ],
        caption('Después, y por qué', const EdgeInsets.fromLTRB(8, 14, 8, 8)),
        Expanded(
          child: shared != null
              ? _sharedList(shared, p)
              : upcoming.isEmpty
              ? empty
              : ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  padding: EdgeInsets.zero,
                  itemCount: upcoming.length,
                  onReorder: (oldIndex, newIndex) =>
                      c.reorderQueue(start + oldIndex, start + newIndex),
                  footer: c.personalDjActive
                      ? caption(
                          'El DJ sigue sumando cuando se acaba: la cola '
                          'nunca termina.',
                          const EdgeInsets.fromLTRB(8, 12, 8, 0),
                        )
                      : null,
                  itemBuilder: (context, index) {
                    final queueIndex = start + index;
                    final track = upcoming[index];
                    final reason = c.personalDjReasons[track.id];
                    return ReorderableDragStartListener(
                      key: ValueKey('$queueIndex:${track.id}'),
                      index: index,
                      child: TrackActionsRegion(
                        controller: c,
                        track: track,
                        extras: [
                          (
                            label: 'Quitar de la cola',
                            run: () => c.removeFromQueue(queueIndex),
                          ),
                          (label: 'Vaciar la cola', run: _clearUpcoming),
                        ],
                        builder: (context, _) => _Row(
                          track: track,
                          subtitle: reason == null || reason.isEmpty
                              ? null
                              : '${track.artist}, '
                                    '${reason[0].toLowerCase()}'
                                    '${reason.substring(1)}',
                          onTap: () => c.playQueueAt(queueIndex),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Drops every upcoming track and keeps the one playing.
  Future<void> _clearUpcoming() async {
    for (var i = c.queue.length - 1; i > c.queueIndex; i--) {
      await c.removeFromQueue(i);
    }
  }

  Widget _sharedList(List<JamQueueEntry> entries, Cristal p) {
    if (entries.isEmpty) {
      return Center(
        child: Text(
          'La cola está vacía',
          style: Cristal.ui(14, weight: 500, color: p.text3),
        ),
      );
    }
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        for (final entry in entries)
          _Row(
            track: Track(
              id: entry.track.key,
              title: entry.track.title,
              artist: entry.track.artist,
              artworkUrl: entry.track.artworkUrl,
              duration: Duration(milliseconds: entry.track.durationMs),
            ),
            subtitle:
                'Por ${scope.jam!.service.participantName(entry.addedBy)}',
            onTap: scope.onOpenJamPanel,
          ),
      ],
    );
  }

  // ---- Ahora suena --------------------------------------------------------

  Widget _nowPlaying(BuildContext context, Cristal p) {
    final t = c.nowTrack;
    if (t == null) {
      return Center(
        child: Text(
          'Nada sonando',
          style: Cristal.ui(14, weight: 500, color: p.text3),
        ),
      );
    }
    final album = t.album?.trim();
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth.clamp(120.0, 300.0);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: ModernCover(track: t, size: side, radius: 24),
              ),
              const SizedBox(height: 20),
              Text(
                t.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(
                  22,
                  weight: 800,
                  color: p.text,
                  tracking: -.03,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t.artist,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(15, weight: 500, color: p.text2),
              ),
              if (album != null && album.isNotEmpty)
                Text(
                  album,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Cristal.ui(13, weight: 500, color: p.text3),
                ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: ModernSignalChip(label: modernFormatLabel(t)),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---- Pie: Jam y sueño ---------------------------------------------------

  Widget _footer(BuildContext context, Cristal p) {
    final jam = scope.jam;
    final live = scope.jamOn && jam != null;
    final left = c.sleepRemaining;
    return Row(
      children: [
        Expanded(
          child: _FooterButton(
            glyph: ModernGlyphs.jam,
            label: live ? 'Jam · ${jam.peopleCount}' : 'Iniciar Jam',
            tooltip: live ? 'Abrir la Jam' : 'Iniciar una Jam',
            onTap: live ? scope.onOpenJamPanel : scope.onStartJam,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _FooterButton(
            glyph: ModernGlyphs.moon,
            label:
                'Sueño: ${left == null ? 'apagado' : modernSleepClock(left)}',
            tooltip: 'Temporizador de sueño',
            onTap: () => showModernSleepSheet(context, c),
          ),
        ),
      ],
    );
  }
}

/// Fila de la cola del tablero: portada 44 r8, título, artista (y motivo) y
/// duración mono. La actual lleva borde de acento.
class _Row extends StatelessWidget {
  const _Row({
    required this.track,
    required this.onTap,
    this.current = false,
    this.subtitle,
  });

  final Track track;
  final VoidCallback onTap;
  final bool current;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = Cristal.of(context);
    final duration = track.duration;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: current ? BorderSide(color: p.accent) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Artwork(
                  track: track,
                  size: 44,
                  radius: 8,
                  artworkContext: ArtworkContext.thumbnailCompact,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(
                          15,
                          weight: 700,
                          color: current ? p.accentStrong : p.text,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle ?? track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(
                          13,
                          weight: 500,
                          color: p.text2,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                if (duration > Duration.zero) ...[
                  const SizedBox(width: 12),
                  Text(
                    '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}',
                    style: Cristal.mono(12, color: p.text2, tracking: 0),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterButton extends StatelessWidget {
  const _FooterButton({
    required this.glyph,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final ModernGlyphData glyph;
  final String label, tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Cristal.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: p.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ModernGlyph(glyph, size: 18, color: p.text),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(15, weight: 700, color: p.text),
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

/// «Mostrar panel»: brings the hidden right panel back.
class ModernAsideReveal extends StatelessWidget {
  const ModernAsideReveal({
    super.key,
    required this.onTap,
    required this.shortcut,
  });

  final VoidCallback onTap;
  final String shortcut;

  @override
  Widget build(BuildContext context) {
    final p = Cristal.of(context);
    return Tooltip(
      message: 'Mostrar panel ($shortcut)',
      child: Material(
        color: Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: p.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ModernGlyph(ModernGlyphs.panel, size: 18, color: p.text),
                const SizedBox(width: 8),
                Text(
                  'Mostrar panel',
                  style: Cristal.ui(15, weight: 700, color: p.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
