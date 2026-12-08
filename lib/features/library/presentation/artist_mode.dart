import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/lyrics/presentation/lyrics_skin.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/lyrics/application/lyrics_service.dart';
import 'package:aurora_music/features/library/presentation/artist_mode_chrome.dart';
import 'package:aurora_music/shared/widgets/artist_mode_notice.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/blurred_cover_backdrop.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';

/// Minimum page height: below it, everything scrolls.
const _minPageHeight = 480.0;

/// "Artist mode": immersive page (full-screen blurred cover, large cover with
/// progress and title on the left, synced lyrics on the right and controls at
/// the bottom). While open, the bottom playback bar is hidden
/// (`MiniPlayerHost.isVisible`): the controls live here.
///
/// Text uses the `BlurredCoverTheme` tone, which guarantees contrast over any
/// cover; without a cover it uses the theme colors. Jam permissions and errors
/// come from [MiniPlayerState] and [MiniPlayerActions], like the bar.
class ArtistModePage extends StatefulWidget {
  const ArtistModePage({
    super.key,
    required this.controller,
    required this.onClose,
    required this.onTogglePlay,
    this.jam,
    this.service,
  });

  final AppController controller;
  final JamController? jam;

  /// Sale del modo (vuelve a Inicio).
  final VoidCallback onClose;
  final VoidCallback onTogglePlay;

  /// Servicio de letras (pruebas); por defecto el de la app.
  final LyricsService? service;

  @override
  State<ArtistModePage> createState() => _ArtistModePageState();
}

class _ArtistModePageState extends State<ArtistModePage> {
  late final LyricsService _service = widget.service ?? LyricsService();
  // La letra tal como llegó (`_raw`) y la que se muestra con su ajuste de
  // tiempos aplicado (`_result`).
  LyricsResult? _raw;
  LyricsResult? _result;
  bool _loading = false;
  String? _trackId;
  int _request = 0;
  int _lastActive = -1;
  // La lista de líneas ya está colocada en la línea activa. Mientras no lo
  // esté se oculta (sin parpadeo de las primeras líneas) y el primer
  // posicionamiento es un salto, no un desplazamiento animado.
  bool _placed = false;
  bool _revealing = false;
  int _revealGen = 0;
  int _lineCount = 0;
  bool _fullscreen = false;
  final Map<int, GlobalKey> _lineKeys = {};
  final _lineScroll = ScrollController();
  final _plainScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    if (_fullscreen) unawaited(WindowControls.setFullscreen(false));
    _plainScroll.dispose();
    _lineScroll.dispose();
    super.dispose();
  }

  void _changed() {
    final track = widget.controller.nowTrack;
    if (track?.id == _trackId) return;
    _trackId = track?.id;
    _request++;
    _lastActive = -1;
    _placed = false;
    _revealing = false;
    _revealGen++;
    _lineKeys.clear();
    _raw = null;
    _result = null;
    _loading = false;
    if (track != null) unawaited(_load(track));
  }

  Future<void> _load(Track track) async {
    final request = _request;
    setState(() => _loading = true);
    try {
      final raw = await _service.load(
        track,
        widget.controller.supportDirectory,
      );
      if (!mounted || request != _request) return;
      _raw = raw;
      final shown = await _service.adjusted(
        track,
        widget.controller.supportDirectory,
        raw,
      );
      if (!mounted || request != _request) return;
      setState(() => _result = shown);
      if (raw.kind == LyricsKind.plain) {
        unawaited(_upgrade(track, request));
      } else if (raw.kind == LyricsKind.synced) {
        unawaited(_autoSync(track, raw, request));
      }
    } catch (_) {
      // Sin letra: se muestra el aviso de siempre.
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  /// Muestra [result] desde el principio de la lista.
  void _show(LyricsResult result) => setState(() {
    _result = result;
    _lastActive = -1;
    _placed = false;
    _revealing = false;
    _revealGen++;
    _lineKeys.clear();
  });

  /// Mide cuándo suena cada línea en el audio real (una vez por pista, en
  /// segundo plano) y, si saca una corrección, la aplica.
  Future<void> _autoSync(Track track, LyricsResult raw, int request) async {
    final changed = await widget.controller.lyricsAutoSync?.run(
      track,
      raw,
      widget.controller.audio.currentSource,
      widget.controller.supportDirectory,
    );
    if (changed != true || !mounted || request != _request) return;
    final shown = await _service.adjusted(
      track,
      widget.controller.supportDirectory,
      raw,
    );
    if (mounted && request == _request) _show(shown);
  }

  /// La letra llegó sin sincronizar: se busca una versión sincronizada que
  /// case (ver [LyricsService.upgradeToSynced]); si no la hay, se le pone hora
  /// con el audio.
  Future<void> _upgrade(Track track, int request) async {
    final root = widget.controller.supportDirectory;
    final plain = _raw;
    try {
      final synced = await _service.upgradeToSynced(track, root);
      if (!mounted || request != _request) return;
      if (synced == null) {
        if (plain != null) unawaited(_autoSync(track, plain, request));
        return;
      }
      _raw = synced;
      final shown = await _service.adjusted(track, root, synced);
      if (!mounted || request != _request) return;
      _show(shown);
      unawaited(_autoSync(track, synced, request));
    } catch (_) {
      // Se queda la letra aproximada.
    }
  }

  /// Aviso cuando la búsqueda terminó sin letra; `null` si hay letra o aún se
  /// busca. Sin letra la página muestra solo la portada, centrada.
  String? get _noLyricsLabel {
    final r = _result;
    if (r == null) return _loading ? null : 'Sin letra para esta pista';
    return switch (r.kind) {
      LyricsKind.notFound => 'Sin letra para esta pista',
      LyricsKind.instrumental => 'Instrumental',
      _ => null,
    };
  }

  /// Texto de la letra para copiar; `null` si no hay.
  String? _copyText() {
    final r = _result;
    if (r == null) return null;
    final text = switch (r.kind) {
      LyricsKind.synced => r.lines.map((l) => l.text).join('\n'),
      LyricsKind.plain => r.text,
      _ => '',
    };
    return text.trim().isEmpty ? null : text;
  }

  Future<void> _copy() async {
    final text = _copyText();
    if (text == null) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showUndoSnackBar(
      ScaffoldMessenger.maybeOf(context),
      const Text('Letra copiada'),
    );
  }

  Future<void> _setFullscreen(bool on) async {
    if (!WindowControls.fullscreenSupported || on == _fullscreen) return;
    if (await WindowControls.setFullscreen(on) && mounted) {
      setState(() => _fullscreen = on);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([c, c.audio, ?widget.jam]),
      builder: (context, _) {
        final state = MiniPlayerState.fromController(c, jam: widget.jam);
        final actions = MiniPlayerActions.forController(
          c,
          jam: widget.jam,
          openPlayer: widget.onClose,
          togglePlay: widget.onTogglePlay,
        );
        final body = MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Builder(
            builder: (context) => _content(context, state, actions),
          ),
        );
        final backdrop = _skin(context).backdrop;
        return backdrop != null
            ? backdrop(context, state.track, body)
            : BlurredCoverBackdrop(track: state.track, child: body);
      },
    );
  }

  Widget _content(
    BuildContext context,
    MiniPlayerState state,
    MiniPlayerActions actions,
  ) {
    final tone = BlurredCoverTheme.of(context);
    final track = state.track;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _fullscreen ? _setFullscreen(false) : widget.onClose(),
        const SingleActivator(LogicalKeyboardKey.f11): () =>
            _setFullscreen(!_fullscreen),
      },
      child: Focus(
        autofocus: true,
        child: _frame(context, state, actions, tone, track),
      ),
    );
  }

  LyricsSkin _skin(BuildContext context) => lyricsSkinFor(themeKindOf(context));

  Widget _frame(
    BuildContext context,
    MiniPlayerState state,
    MiniPlayerActions actions,
    CoverTone tone,
    Track? track,
  ) {
    return Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: tone.foreground),
        child: IconTheme.merge(
          data: IconThemeData(color: tone.foreground),
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxWidth < 760;
              // SafeArea: en Android la barra de estado y la de navegación
              // no deben tapar «Salir» ni los controles (en pantalla completa
              // inmersiva los márgenes valen 0).
              final page = SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 16 : 40,
                    8,
                    compact ? 16 : 40,
                    12,
                  ),
                  child: Column(
                    children: [
                      ArtistModeTopBar(
                        tone: tone,
                        compact: compact,
                        fullscreen: _fullscreen,
                        canCopy: _copyText() != null,
                        onCopy: _copy,
                        onExit: widget.onClose,
                        onToggleFullscreen: () => _setFullscreen(!_fullscreen),
                        onExitFullscreen: () => _setFullscreen(false),
                        onMaximize: () => WindowControls.invoke('maximize'),
                      ),
                      Expanded(
                        child: track == null
                            ? Center(
                                child: Text(
                                  'No suena nada',
                                  style: TextStyle(color: tone.secondary),
                                ),
                              )
                            : compact
                            ? _compactBody(context, state, actions, track, tone)
                            : _wideBody(context, state, actions, track, tone),
                      ),
                      ArtistModeControls(
                        controller: widget.controller,
                        state: state,
                        actions: actions,
                        tone: tone,
                      ),
                    ],
                  ),
                ),
              );
              // Con la página muy baja (barras, texto grande) todo se
              // desplaza en lugar de desbordar.
              final h = box.hasBoundedHeight
                  ? math.max(box.maxHeight, _minPageHeight)
                  : _minPageHeight;
              return h > box.maxHeight
                  ? SingleChildScrollView(
                      child: SizedBox(height: h, child: page),
                    )
                  : page;
            },
          ),
        ),
      ),
    );
  }

  Widget _wideBody(
    BuildContext context,
    MiniPlayerState state,
    MiniPlayerActions actions,
    Track track,
    CoverTone tone,
  ) => LayoutBuilder(
    builder: (context, box) {
      final label = _noLyricsLabel;
      if (label != null) {
        return _noLyricsBody(context, state, actions, track, tone, label, box);
      }
      final left = math.min(box.maxWidth * .38, 440.0);
      // La portada deja sitio al progreso y al título bajo ella.
      final cover = math.max(96.0, math.min(left, box.maxHeight - 150));
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: left,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: cover,
                child: _identity(context, state, actions, track, tone, cover),
              ),
            ),
          ),
          const SizedBox(width: 48),
          Expanded(child: _lyrics(context, state, actions, tone, large: true)),
        ],
      );
    },
  );

  Widget _compactBody(
    BuildContext context,
    MiniPlayerState state,
    MiniPlayerActions actions,
    Track track,
    CoverTone tone,
  ) {
    final label = _noLyricsLabel;
    if (label != null) {
      return LayoutBuilder(
        builder: (context, box) =>
            _noLyricsBody(context, state, actions, track, tone, label, box),
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Artwork(
              track: track,
              size: 72,
              artworkContext: ArtworkContext.thumbnailDetail,
              radius: _skin(context).compactCoverRadius ?? 8,
            ),
            const SizedBox(width: 12),
            Expanded(child: _titles(context, state, track, tone)),
          ],
        ),
        const SizedBox(height: 4),
        ArtistModeProgress(state: state, actions: actions, tone: tone),
        const SizedBox(height: 8),
        Expanded(child: _lyrics(context, state, actions, tone, large: false)),
      ],
    );
  }

  /// Portada, progreso, título y artista (columna izquierda).
  Widget _identity(
    BuildContext context,
    MiniPlayerState state,
    MiniPlayerActions actions,
    Track track,
    CoverTone tone,
    double cover,
  ) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        label: 'Portada de ${track.title}',
        child: _coverFrame(
          context,
          Artwork(
            track: track,
            size: cover,
            artworkContext: ArtworkContext.playerDetail,
            radius: _skin(context).cover == null ? 6 : 0,
          ),
          cover,
        ),
      ),
      const SizedBox(height: 4),
      ArtistModeProgress(state: state, actions: actions, tone: tone),
      _titles(context, state, track, tone, center: true),
      ?_skin(context).meta?.call(context, tone),
    ],
  );

  Widget _coverFrame(BuildContext context, Widget artwork, double size) =>
      _skin(context).cover?.call(context, artwork, size) ?? artwork;

  Widget _titles(
    BuildContext context,
    MiniPlayerState state,
    Track track,
    CoverTone tone, {
    bool center = false,
  }) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style:
              _skin(context).title?.call(context, tone) ??
              text.titleMedium?.copyWith(
                color: tone.foreground,
                fontWeight: FontWeight.w700,
              ),
        ),
        Text(
          miniSubtitle(state),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style:
              _skin(context).subtitle?.call(context, tone) ??
              text.bodyMedium?.copyWith(color: tone.secondary),
        ),
      ],
    );
  }

  /// Sin letra: una sola portada, centrada en la página, con el progreso y el
  /// título debajo. El aviso se oculta solo a los pocos segundos.
  Widget _noLyricsBody(
    BuildContext context,
    MiniPlayerState state,
    MiniPlayerActions actions,
    Track track,
    CoverTone tone,
    String label,
    BoxConstraints box,
  ) {
    // La portada deja sitio al progreso, al título y al aviso bajo ella.
    final cover = math.max(
      96.0,
      math.min(math.min(box.maxWidth, 440.0), box.maxHeight - 170),
    );
    return Center(
      child: SizedBox(
        width: cover,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _identity(context, state, actions, track, tone, cover),
            const SizedBox(height: 8),
            LyricsFadingNotice(
              key: ValueKey(track.id),
              label: label,
              style: TextStyle(color: tone.secondary),
            ),
          ],
        ),
      ),
    );
  }

  /// Lleva la línea activa a su sitio. Con [jump] (primera colocación) salta sin
  /// animar: el ListView es perezoso y la línea puede no estar construida, así
  /// que se salta a una posición estimada y se reintenta hasta que exista.
  void _reveal({required int gen, required bool jump, int tries = 0}) {
    if (!mounted || gen != _revealGen) return;
    final ctx = _lineKeys[_lastActive]?.currentContext;
    if (ctx != null && ctx.mounted) {
      Scrollable.ensureVisible(
        ctx,
        alignment: .35,
        duration: jump || MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
      if (jump) {
        _revealing = false;
        setState(() => _placed = true);
      }
      return;
    }
    if (!jump) return;
    if (tries >= 8 || _lineCount == 0) {
      _revealing = false;
      setState(() => _placed = true);
      return;
    }
    if (_lineScroll.hasClients && _lineScroll.position.hasContentDimensions) {
      final p = _lineScroll.position;
      final total = p.maxScrollExtent + p.viewportDimension;
      p.jumpTo(
        (total * _lastActive / _lineCount).clamp(0.0, p.maxScrollExtent),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _reveal(gen: gen, jump: true, tries: tries + 1),
    );
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _lyrics(
    BuildContext context,
    MiniPlayerState state,
    MiniPlayerActions actions,
    CoverTone tone, {
    required bool large,
  }) {
    final result = _result;
    final message = TextStyle(color: tone.secondary);
    if (result == null ||
        result.kind == LyricsKind.notFound ||
        result.kind == LyricsKind.instrumental) {
      // Sin letra no se llega aquí (ver [_noLyricsLabel]): solo «buscando».
      return Center(child: Text('Buscando letra…', style: message));
    }
    final size = large ? 30.0 : 22.0;
    if ((result.kind == LyricsKind.plain || result.lines.isEmpty) &&
        state.duration <= Duration.zero) {
      return Scrollbar(
        controller: _plainScroll,
        child: SingleChildScrollView(
          controller: _plainScroll,
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            result.text,
            style: TextStyle(
              color: tone.foreground,
              fontSize: size * .7,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    // Sin sincronizar (LRCLIB no tiene versión que case con esta duración): las
    // líneas se reparten a lo largo de la pista para que la letra avance igual.
    final approx = result.kind == LyricsKind.plain || result.lines.isEmpty
        ? LyricsService.spreadLines(result.text, state.duration)
        : const <LyricLine>[];
    final isApprox = approx.isNotEmpty;
    final lines = isApprox ? approx : result.lines;
    final position = widget.controller.audio.position;
    final active = lines.lastIndexWhere(
      (line) => line.at.inMilliseconds <= position.inMilliseconds,
    );
    _lineCount = lines.length;
    // Antes de la primera línea no hay nada que centrar: el inicio es correcto.
    if (!_placed && active < 0) _placed = true;
    final changed = active != _lastActive;
    _lastActive = active;
    if (!_placed) {
      if (!_revealing) {
        _revealing = true;
        final gen = _revealGen;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reveal(gen: gen, jump: true),
        );
      }
    } else if (changed) {
      final gen = _revealGen;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _reveal(gen: gen, jump: false),
      );
    }
    final list = Opacity(
      opacity: _placed ? 1 : 0,
      child: ShaderMask(
        // Las líneas se funden arriba y abajo, como en el reproductor de Apple.
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0, .12, .88, 1],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: ListView.builder(
          controller: _lineScroll,
          padding: EdgeInsets.symmetric(vertical: large ? 120 : 60),
          itemCount: lines.length,
          itemBuilder: (context, i) {
            final line = lines[i];
            final on = i == active;
            return Padding(
              key: _lineKeys.putIfAbsent(i, GlobalKey.new),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: state.canSeek && state.duration > Duration.zero
                    ? () => actions.seek(
                        line.at.inMilliseconds / state.duration.inMilliseconds,
                      )
                    : null,
                // La línea activa va en blanco, grande y en negrita; el resto se
                // atenúa y se encoge, para que se vea de un vistazo por dónde va.
                child: _line(context, tone, line.text, on, size),
              ),
            );
          },
        ),
      ),
    );
    return list;
  }

  Widget _line(
    BuildContext context,
    CoverTone tone,
    String text,
    bool on,
    double size,
  ) {
    final skin = _skin(context);
    final shown = text.isEmpty ? '♪' : text;
    final style =
        skin.lineStyle?.call(context, tone, active: on, size: size) ??
        TextStyle(
          color: on ? tone.foreground : tone.secondary.withValues(alpha: .55),
          fontSize: on ? size * 1.12 : size * .88,
          height: 1.25,
          fontWeight: on ? FontWeight.w800 : FontWeight.w500,
        );
    final custom = skin.lineBuilder;
    if (custom != null) {
      return custom(
        context,
        LyricsLineArgs(
          text: shown,
          active: on,
          size: size,
          tone: tone,
          style: style,
        ),
      );
    }
    return AnimatedDefaultTextStyle(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      style: style,
      child: Text(shown),
    );
  }
}
