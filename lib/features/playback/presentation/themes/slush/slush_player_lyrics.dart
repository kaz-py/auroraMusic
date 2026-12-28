import 'dart:async';

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/lyrics/application/lyrics_service.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_player_style.dart';

/// Lyrics card (desktop): lines around the active one with a lime underline,
/// source, LRC import and volume. [snippet] (mobile) paints only the previous,
/// active and next line, without a card; [onTap] opens it.
class SlushLyricsCard extends StatefulWidget {
  const SlushLyricsCard({
    super.key,
    required this.controller,
    this.service,
    this.snippet = false,
    this.onTap,
  });
  final AppController controller;
  final LyricsService? service;
  final bool snippet;
  final VoidCallback? onTap;
  @override
  State<SlushLyricsCard> createState() => _SlushLyricsCardState();
}

class _SlushLyricsCardState extends State<SlushLyricsCard> {
  late final LyricsService _service = widget.service ?? LyricsService();
  // The lyrics as received (`_raw`) and as shown with their adjustment.
  LyricsResult? _raw;
  LyricsResult? _result;
  String? _id;
  int _request = 0;
  bool _loading = false;
  double _lastVolume = .75;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  void _sync() {
    final track = widget.controller.nowTrack;
    if (track?.id == _id) return;
    _id = track?.id;
    _raw = null;
    _result = null;
    final request = ++_request;
    if (track == null) return;
    _loading = true;
    unawaited(_load(track, request));
  }

  Future<void> _load(Track track, int request) async {
    final root = widget.controller.supportDirectory;
    try {
      final raw = await _service.load(track, root);
      if (!mounted || request != _request) return;
      _raw = raw;
      final shown = await _service.adjusted(track, root, raw);
      if (!mounted || request != _request) return;
      setState(() => _result = shown);
      if (raw.kind == LyricsKind.plain) {
        unawaited(_upgrade(track, request));
      } else if (raw.kind == LyricsKind.synced) {
        unawaited(_autoSync(track, raw, request));
      }
    } catch (_) {
      // No lyrics: the usual notice is shown.
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  /// Measures when each line plays in the real audio (once per track, in the
  /// background) and applies any correction it finds.
  Future<void> _autoSync(Track track, LyricsResult raw, int request) async {
    final root = widget.controller.supportDirectory;
    final changed = await widget.controller.lyricsAutoSync?.run(
      track,
      raw,
      widget.controller.audio.currentSource,
      root,
    );
    if (changed != true || !mounted || request != _request) return;
    final shown = await _service.adjusted(track, root, raw);
    if (mounted && request == _request) setState(() => _result = shown);
  }

  /// Untimed lyrics: look for a matching synced version; if there is none,
  /// time them against the audio.
  Future<void> _upgrade(Track track, int request) async {
    final root = widget.controller.supportDirectory;
    final plain = _raw;
    try {
      final up = await _service.upgradeToSynced(track, root);
      if (!mounted || request != _request) return;
      if (up == null) {
        if (plain != null) unawaited(_autoSync(track, plain, request));
        return;
      }
      _raw = up;
      final shown = await _service.adjusted(track, root, up);
      if (!mounted || request != _request) return;
      setState(() => _result = shown);
      unawaited(_autoSync(track, up, request));
    } catch (_) {
      // The approximate lyrics stay.
    }
  }

  Future<void> _import() async {
    final track = widget.controller.nowTrack;
    if (track == null) return;
    final request = ++_request;
    try {
      final r = await _service.importFile(
        track,
        widget.controller.supportDirectory,
      );
      if (mounted && request == _request && r != null) {
        _raw = r;
        setState(() => _result = r);
      }
    } catch (_) {}
  }

  String get _chip {
    final r = _result;
    if (_loading) return 'Buscando…';
    if (r == null || r.kind == LyricsKind.notFound) return 'Sin letra';
    if (r.kind == LyricsKind.instrumental) return 'Instrumental';
    return r.source.isEmpty ? 'Letra' : r.source;
  }

  /// Card label: lyrics state and source.
  String _header(bool synced) {
    final r = _result;
    if (_loading || r == null || r.kind != LyricsKind.synced) {
      final tail = _chip;
      return 'LETRAS DINÁMICAS · ${tail.toUpperCase()}';
    }
    return 'LETRAS DINÁMICAS · SINCRONIZADAS';
  }

  /// Mobile: three lines (previous, active, next) over the lilac background.
  Widget _snippet(BuildContext context) {
    final c = widget.controller;
    final p = context.slush;
    final r = _result;
    return ListenableBuilder(
      listenable: c.audio,
      builder: (context, _) {
        final lines = r == null
            ? const <LyricLine>[]
            : r.kind == LyricsKind.synced
            ? r.lines
            : r.kind == LyricsKind.plain
            ? LyricsService.spreadLines(r.text, c.audio.duration)
            : const <LyricLine>[];
        String at(int k) => k >= 0 && k < lines.length ? lines[k].text : '';
        final i = lines.lastIndexWhere((l) => l.at <= c.audio.position);
        final dim = TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: p.ink2,
        );
        final body = lines.isEmpty
            ? Text(
                _loading ? 'Buscando letra…' : 'Esta pista no tiene letra.',
                textAlign: TextAlign.center,
                style: dim,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (k, style) in [
                    (i - 1, dim),
                    (i, slushHeadline(24, height: 1.15, color: p.ink)),
                    (i + 1, dim),
                  ])
                    if (at(k).isNotEmpty || k == i)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          at(k),
                          textAlign: TextAlign.center,
                          maxLines: k == i ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                      ),
                ],
              );
        return Semantics(
          button: widget.onTap != null,
          label: 'Letra de la canción',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 88),
              child: Center(child: body),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.snippet) return _snippet(context);
    final c = widget.controller;
    final p = context.slush;
    final r = _result;
    final synced = r != null && r.kind == LyricsKind.synced;
    final plain = r == null || synced
        ? const <String>[]
        : r.text
              .split(RegExp(r'\r?\n'))
              .where((l) => l.trim().isNotEmpty)
              .toList();
    final muted = c.audio.volume <= 0;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.paper,
          borderRadius: BorderRadius.circular(SlushRadius.r24),
          border: Border.fromBorderSide(p.borderSoft),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: LayoutBuilder(
            builder: (context, box) {
              // shortcut: threshold based on text scale, not measured.
              final scale = MediaQuery.textScalerOf(context).scale(1);
              final scroll = box.maxHeight < 120 + 160 * scale;
              final body = synced
                  ? ListenableBuilder(
                      listenable: c.audio,
                      builder: (context, _) => _SyncedScroll(
                        lines: r.lines,
                        active: r.lines.lastIndexWhere(
                          (l) =>
                              l.at.inMilliseconds <=
                              c.audio.position.inMilliseconds,
                        ),
                      ),
                    )
                  : plain.isNotEmpty
                  // Untimed: spread across the track (like artist mode) and,
                  // without a duration yet, show the plain text.
                  ? ListenableBuilder(
                      listenable: c.audio,
                      builder: (context, _) {
                        final lines = LyricsService.spreadLines(
                          r!.text,
                          c.audio.duration,
                        );
                        if (lines.isNotEmpty) {
                          return _SyncedScroll(
                            lines: lines,
                            active: lines.lastIndexWhere(
                              (l) => l.at <= c.audio.position,
                            ),
                          );
                        }
                        return ListView(
                          children: [
                            for (final l in plain)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 5,
                                ),
                                child: Text(l, style: _lineStyle(false)),
                              ),
                          ],
                        );
                      },
                    )
                  : Center(
                      child: Text(
                        _loading
                            ? 'Buscando letras…'
                            : 'Esta pista no tiene letra.',
                        textAlign: TextAlign.center,
                        style: _lineStyle(true),
                      ),
                    );
              final column = Column(
                mainAxisSize: scroll ? MainAxisSize.min : MainAxisSize.max,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _header(synced),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: slushMono(11, color: p.ink2, letterSpacing: 1.2),
                  ),
                  const SizedBox(height: SlushSpacing.s12),
                  scroll
                      ? SizedBox(height: 120, child: body)
                      : Expanded(child: body),
                  const SizedBox(height: SlushSpacing.s12),
                  Wrap(
                    spacing: SlushSpacing.s8,
                    runSpacing: SlushSpacing.s8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SlushPressable(
                        elevation: SlushElevation.none,
                        onTap: c.nowTrack == null ? null : _import,
                        child: Material(
                          color: p.paper,
                          shape: StadiumBorder(side: p.border),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.file_download_outlined,
                                  size: 18,
                                  color: p.ink,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'IMPORTAR LRC',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: slushInkLabel(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Tooltip(
                        message: muted ? 'Activar sonido' : 'Silenciar',
                        child: SlushPressable(
                          elevation: SlushElevation.none,
                          onTap: () {
                            if (muted) {
                              c.setVolume(_lastVolume);
                            } else {
                              _lastVolume = c.audio.volume;
                              c.setVolume(0);
                            }
                            setState(() {});
                          },
                          child: Material(
                            color: p.paper,
                            shape: CircleBorder(side: p.border),
                            child: SizedBox.square(
                              dimension: SlushControl.touch,
                              child: Center(
                                child: Icon(
                                  muted
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                  size: 20,
                                  color: p.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
              // No room for header + lyrics + controls (mobile with large
              // text): the card scrolls instead of overflowing.
              return scroll ? SingleChildScrollView(child: column) : column;
            },
          ),
        ),
      ),
    );
  }

  TextStyle _lineStyle(bool message) => TextStyle(
    fontFamily: 'Inter',
    fontSize: message ? 14 : 15,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: message ? context.slush.ink2 : context.slush.ink,
  );
}

/// Synced lyrics: list with the active line centred (24, ink over lilac); the
/// rest in `ink3` w600. Scrolling is smooth (280 ms, drawer curve) and instant
/// with reduced motion or the first time; 40 % padding above and below so any
/// line can be centred.
class _SyncedScroll extends StatefulWidget {
  const _SyncedScroll({required this.lines, required this.active});
  final List<LyricLine> lines;
  final int active;
  @override
  State<_SyncedScroll> createState() => _SyncedScrollState();
}

class _SyncedScrollState extends State<_SyncedScroll> {
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  bool _first = true;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_SyncedScroll old) {
    super.didUpdateWidget(old);
    if (!identical(old.lines, widget.lines)) {
      _keys.clear();
      _first = true;
    }
    if (old.active != widget.active || !identical(old.lines, widget.lines)) {
      _reveal();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal({int tries = 4}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.active < 0) return;
      final target = _keys[widget.active]?.currentContext;
      if (target != null) {
        final instant = _first || SlushMotion.reduce(context);
        _first = false;
        Scrollable.ensureVisible(
          target,
          alignment: .5,
          duration: instant ? Duration.zero : SlushMotion.sheetIn,
          curve: SlushMotion.drawer,
        );
      } else if (tries > 0 && _scroll.hasClients) {
        // Lazy list: the line does not exist yet; jump to its area
        // (proportional to the measured extent, heights vary) and retry.
        final max = _scroll.position.maxScrollExtent;
        final n = widget.lines.length;
        _scroll.jumpTo(
          (max * widget.active / (n > 1 ? n - 1 : 1)).clamp(0.0, max),
        );
        _reveal(tries: tries - 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    return LayoutBuilder(
      builder: (context, box) => ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.symmetric(vertical: box.maxHeight * .4),
        itemCount: widget.lines.length,
        itemBuilder: (context, i) {
          final on = i == widget.active;
          final text = widget.lines[i].text;
          return Padding(
            key: _keys.putIfAbsent(i, GlobalKey.new),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: on
                ? DecoratedBox(
                    // Lime underline (Slush signature): band on the lower
                    // third of the active line; in dark mode, a rule under
                    // cream text (cream on lime is unreadable).
                    decoration: slushIsDark(context)
                        ? const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: Slush.lime, width: 4),
                            ),
                          )
                        : BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Slush.lime.withValues(alpha: 0),
                                Slush.lime.withValues(alpha: 0),
                                Slush.lime,
                                Slush.lime,
                              ],
                              stops: const [0, .62, .62, 1],
                            ),
                          ),
                    child: Text(
                      text,
                      style: slushHeadline(26, height: 1.2, color: p.ink),
                    ),
                  )
                : Text(
                    text,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: p.ink3,
                    ),
                  ),
          );
        },
      ),
    );
  }
}
