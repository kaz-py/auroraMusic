import 'package:aurora_music/features/friends/presentation/friends_page.dart';
import 'package:flutter/material.dart';
import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_panel.dart'
    show jamTrackAsTrack;
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';
import 'package:aurora_music/shared/widgets/studio_symbols.dart';
import 'package:aurora_music/features/studio/presentation/studio_transport_buttons.dart';

export 'package:aurora_music/features/studio/presentation/studio_transport_buttons.dart';

class StudioTransport extends StatefulWidget {
  const StudioTransport({
    super.key,
    required this.controller,
    required this.onLyrics,
    required this.onVinyl,
    required this.onQueue,
    required this.onOpenPlayer,
    this.jam,
    this.onJam,
    this.onStartJam,
    this.shortcuts,
  });
  final AppController controller;
  final VoidCallback onLyrics, onVinyl, onQueue, onOpenPlayer;

  /// Para mostrar el atajo actual en los tooltips.
  final ShortcutService? shortcuts;

  /// Con una Jam activa la barra refleja rol, modo y permisos de la sesión.
  final JamController? jam;
  final VoidCallback? onJam, onStartJam;
  @override
  State<StudioTransport> createState() => _StudioTransportState();
}

class _StudioTransportState extends State<StudioTransport> {
  double? _scrub;
  String? _scrubTrack;
  // Brasa: el thumb de la barra solo aparece al pasar el ratón.
  final _hover = ValueNotifier<bool>(false);
  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.controller,
      ?widget.jam,
      ?widget.shortcuts,
    ]),
    builder: (context, _) {
      final c = widget.controller;
      final j = widget.jam;
      final eqShortcut = widget.shortcuts?.labelOf(ShortcutId.equalizer);
      final jamOn = j != null && j.active;
      // Con audio de Jam, la pista y los permisos salen de la sesión.
      final jamAudio = _jamAudio;
      final jamEntry = jamAudio
          ? j!.service.queue
                .where((e) => e.id == j.bridge.currentEntryId)
                .firstOrNull
          : null;
      final track = jamAudio
          ? (jamEntry == null ? null : jamTrackAsTrack(jamEntry.track))
          : c.currentTrack;
      final colors = Theme.of(context).colorScheme;
      final modern = isModern(context);
      final brasa = isBrasa(context);
      final large = MediaQuery.textScalerOf(context).scale(1) > 1.5;
      return LayoutBuilder(
        builder: (context, constraints) {
          // Con Jam activa la píldora necesita sitio: el modo ancho empieza más tarde.
          final wide = constraints.maxWidth >= (jamOn ? 1350 : 1100) && !large;
          final info = Row(
            children: [
              if (track != null)
                Artwork(
                  track: track,
                  artworkContext: wide
                      ? ArtworkContext.transport
                      : ArtworkContext.thumbnailCompact,
                  radius: brasa ? 4 : (modern ? 8 : 2),
                )
              else
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: brasa ? Brasa.obsidian : colors.surfaceContainerLow,
                    borderRadius: StudioPalette.of(context),
                    boxShadow: brasa
                        ? null
                        : modern
                        ? Tracky.warmShadow
                        : const [
                            BoxShadow(
                              color: Colors.black,
                              offset: Offset(2, 3),
                            ),
                          ],
                  ),
                  child: Icon(StudioSymbols.musicNote, color: colors.primary),
                ),
              SizedBox(width: brasa ? 12 : 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track?.title ?? 'Elige una canción',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: brasa
                          ? const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Brasa.cream,
                            )
                          : modern
                          ? const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              letterSpacing: -.15,
                              fontWeight: FontWeight.w600,
                            )
                          : const TextStyle(
                              fontFamily: 'Newsreader',
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                    ),
                    if (track != null)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => c.openArtist(track.artist),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                jamAudio
                                    ? '${track.artist} · Jam'
                                    : track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: brasa
                                      ? Brasa.steel
                                      : modern && !isSlush(context)
                                      ? Tracky.slate
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Brasa: marca estática de «sonando» (sin animación continua).
              if (brasa && track != null && c.audio.isPlaying)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.graphic_eq, size: 14, color: Brasa.accent),
                ),
              if (wide)
                IconButton(
                  tooltip: 'Favorito',
                  onPressed: track == null
                      ? null
                      : () => c.toggleFavorite(track),
                  icon: Icon(
                    track != null && c.favoriteIds.contains(track.id)
                        ? Icons.favorite
                        : StudioSymbols.favorite,
                    size: 20,
                    color: colors.primary,
                  ),
                ),
              if (wide) SendToFriendButton(track: track),
            ],
          );
          final transport = Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (wide)
                IconButton(
                  tooltip: 'Aleatorio',
                  onPressed: track == null || jamAudio
                      ? null
                      : () => c.setShuffle(!c.shuffle),
                  icon: Icon(
                    StudioSymbols.shuffle,
                    size: 18,
                    color: c.shuffle
                        ? (modern || brasa
                              ? colors.onSurface
                              : colors.primaryContainer)
                        : colors.onSurfaceVariant,
                  ),
                ),
              TransportPreviousButton(controller: c, jam: j, size: 18),
              _play(c),
              _next(c, 18, track != null),
              if (wide)
                IconButton(
                  tooltip: 'Repetir',
                  onPressed: track == null || jamAudio ? null : c.cycleRepeat,
                  icon: Icon(
                    StudioSymbols.repeat,
                    size: 18,
                    color: c.repeat == RepeatMode.off
                        ? colors.onSurfaceVariant
                        : (brasa ? colors.onSurface : colors.primaryContainer),
                  ),
                ),
            ],
          );
          final tight = constraints.maxWidth < 400;
          final progress = _progress(c, track != null);
          final jamControl = jamOn
              ? JamPill(
                  jam: j,
                  onTap: widget.onJam ?? () {},
                  compact: wide && constraints.maxWidth < 1500,
                )
              : IconButton(
                  tooltip: 'Iniciar una Jam',
                  onPressed: widget.onStartJam,
                  icon: const Icon(StudioSymbols.groups, size: 18),
                );
          final bar = Container(
            // Slush: en filas apiladas la cápsula completa recorta tiempos y
            // botones en las esquinas; allí radio menor y más margen lateral.
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 24 : (isSlush(context) ? 20 : 12),
              vertical: wide ? 8 : (isSlush(context) ? 8 : 6),
            ),
            decoration: brasa
                ? const BoxDecoration(
                    color: Brasa.void_,
                    border: Border(top: BorderSide(color: Brasa.ash)),
                  )
                : isSlush(context)
                ? BoxDecoration(
                    color: context.slush.paper,
                    borderRadius: BorderRadius.circular(
                      wide ? SlushRadius.pill : SlushRadius.r32,
                    ),
                    border: Border.fromBorderSide(context.slush.border),
                  )
                : modern
                ? BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: Tracky.warmShadow,
                  )
                : BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    border: Border(
                      top: BorderSide(color: colors.surfaceContainerHigh),
                    ),
                  ),
            child: wide
                ? SizedBox(
                    height: 80,
                    child: Row(
                      children: [
                        SizedBox(
                          width: brasa ? 320 : 280,
                          child: InkWell(
                            onTap: track == null ? null : widget.onOpenPlayer,
                            child: info,
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              transport,
                              SizedBox(
                                height: brasa ? 20 : 32,
                                child: progress,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        SizedBox(
                          width: jamOn
                              ? (constraints.maxWidth < 1500 ? 660 : 700)
                              : 490,
                          child: Row(
                            children: [
                              jamControl,
                              if (brasa)
                                IconButton(
                                  tooltip: 'Letras',
                                  onPressed: widget.onLyrics,
                                  icon: const Icon(
                                    StudioSymbols.lyrics,
                                    size: 18,
                                  ),
                                )
                              else
                                TextButton.icon(
                                  onPressed: widget.onLyrics,
                                  icon: const Icon(
                                    StudioSymbols.lyrics,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Letras',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              IconButton(
                                tooltip: 'Modo Vinilo',
                                onPressed: widget.onVinyl,
                                icon: const Icon(StudioSymbols.album, size: 18),
                              ),
                              IconButton(
                                tooltip: 'Abrir cola',
                                onPressed: widget.onQueue,
                                icon: const Icon(
                                  StudioSymbols.queueMusic,
                                  size: 18,
                                ),
                              ),
                              TransportEqualizerButton(
                                controller: c,
                                shortcut: eqShortcut,
                              ),
                              const Icon(StudioSymbols.volumeUp, size: 16),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4,
                                    thumbShape: RoundSliderThumbShape(
                                      enabledThumbRadius: brasa ? 5 : 3,
                                    ),
                                    overlayShape: const RoundSliderOverlayShape(
                                      overlayRadius: 12,
                                    ),
                                  ),
                                  child: Slider(
                                    semanticFormatterCallback: (value) =>
                                        'Volumen ${(value * 100).round()} por ciento',
                                    value: c.audio.volume.clamp(0, 1),
                                    onChanged: c.setVolume,
                                  ),
                                ),
                              ),
                              if (!brasa)
                                Text(
                                  '${(c.audio.volume * 100).round()}%',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 9,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: track == null ? null : widget.onOpenPlayer,
                              child: info,
                            ),
                          ),
                          _play(c),
                          _next(c, 24, track != null),
                          IconButton(
                            tooltip: 'Letras',
                            onPressed: widget.onLyrics,
                            icon: const Icon(StudioSymbols.lyrics),
                          ),
                          if (!jamOn && !tight) jamControl,
                          // Sin sitio (estrecho o texto grande) el EQ pasa al
                          // menú de desbordamiento, con «Iniciar una Jam» si
                          // tampoco cabe su botón.
                          if (!tight && !large)
                            TransportEqualizerButton(
                              controller: c,
                              shortcut: eqShortcut,
                              size: 24,
                            )
                          else
                            TransportOverflowMenu(
                              controller: c,
                              shortcut: eqShortcut,
                              onStartJam: jamOn || !tight
                                  ? null
                                  : widget.onStartJam,
                            ),
                        ],
                      ),
                      if (jamOn)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: jamControl,
                        ),
                      progress,
                    ],
                  ),
          );
          return modern && !brasa
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: bar,
                )
              : bar;
        },
      );
    },
  );
  bool get _jamAudio => transportJamAudio(widget.controller, widget.jam);

  Widget _play(AppController c) =>
      TransportPlayButton(controller: c, jam: widget.jam);

  Widget _next(AppController c, double size, bool hasTrack) =>
      TransportNextButton(
        controller: c,
        jam: widget.jam,
        size: size,
        hasTrack: hasTrack,
      );

  Widget _progress(AppController c, bool hasTrack) {
    final j = widget.jam;
    final key = _jamAudio ? 'jam' : c.currentTrack?.id;
    final seekable = hasTrack && (!_jamAudio || j!.isHost);
    final duration = c.audio.duration.inMilliseconds;
    final position =
        (_scrubTrack == key ? _scrub : null) ??
        c.audio.position.inMilliseconds.toDouble();
    final modern = isModern(context);
    final brasa = isBrasa(context);
    final timeStyle = brasa
        ? const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            color: Brasa.steel,
            fontFeatures: [FontFeature.tabularFigures()],
          )
        : modern
        ? const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: -.11,
            fontFeatures: [FontFeature.tabularFigures()],
          )
        : const TextStyle(fontFamily: 'monospace', fontSize: 10);
    final ink = Theme.of(context).colorScheme.onSurface;
    Widget scrubber(bool showThumb) => SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: brasa ? 4 : (modern ? 3 : 6),
        thumbShape: brasa
            ? RoundSliderThumbShape(
                enabledThumbRadius: showThumb || _scrub != null ? 6 : 0,
                elevation: 0,
                pressedElevation: 0,
              )
            : modern
            ? const RoundSliderThumbShape(enabledThumbRadius: 5)
            : const _StudioNeedle(),
        overlayShape: brasa
            ? SliderComponentShape.noOverlay
            : const RoundSliderOverlayShape(overlayRadius: 14),
        activeTrackColor: brasa || modern ? ink : null,
        inactiveTrackColor: brasa
            ? Brasa.ash
            : modern && !isSlush(context)
            ? Tracky.slate.withValues(alpha: .28)
            : null,
        thumbColor: brasa
            ? Brasa.cream
            : isSlush(context)
            ? context.slush.violetAccent
            : modern
            ? Tracky.coral
            : null,
      ),
      child: Slider(
        semanticFormatterCallback: (value) =>
            'Posición de reproducción ${Duration(milliseconds: value.round()).inSeconds} segundos',
        value: position.clamp(0, duration > 0 ? duration.toDouble() : 1),
        max: duration > 0 ? duration.toDouble() : 1,
        onChangeStart: duration <= 0 || !seekable
            ? null
            : (value) {
                _scrubTrack = key;
              },
        onChanged: duration <= 0 || !seekable
            ? null
            : (value) => setState(() => _scrub = value),
        onChangeEnd: duration <= 0 || !seekable
            ? null
            : (value) {
                if (_scrubTrack == key) {
                  final to = Duration(milliseconds: value.toInt());
                  _jamAudio ? j!.seek(to) : c.seek(to);
                }
                setState(() {
                  _scrub = null;
                  _scrubTrack = null;
                });
              },
      ),
    );
    return RepaintBoundary(
      child: Row(
        children: [
          Text(
            studioTime(Duration(milliseconds: position.toInt())),
            style: timeStyle,
          ),
          Expanded(
            child: brasa
                ? MouseRegion(
                    onEnter: (_) => _hover.value = true,
                    onExit: (_) => _hover.value = false,
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _hover,
                      builder: (_, over, _) => scrubber(over),
                    ),
                  )
                : scrubber(false),
          ),
          Text(studioTime(c.audio.duration), style: timeStyle),
        ],
      ),
    );
  }
}

class _StudioNeedle extends SliderComponentShape {
  const _StudioNeedle();
  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(4, 14);
  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    context.canvas.drawRect(
      Rect.fromCenter(center: center, width: 4, height: 14),
      Paint()..color = sliderTheme.thumbColor ?? Colors.white,
    );
    context.canvas.drawLine(
      center.translate(0, -6),
      center.translate(0, 6),
      Paint()
        ..color = StudioPalette.well
        ..strokeWidth = 1,
    );
  }
}
