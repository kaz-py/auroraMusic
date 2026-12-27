import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_up_next.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_glyph.dart';
import 'package:aurora_music/shared/theme/modern_shell_aura.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_download_button.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_desktop_controls.dart'
    show MiniPlayerInfoTap;
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/features/playback/presentation/themes/modern/modern_mini_parts.dart';

/// Floating player capsule of Modern on desktop (with the rail), as in the
/// board: up-next capsules, the progress wave followed by the faint waves of
/// the next tracks, and track · transport · utilities.
///
/// Responsive: by bar width (corrected by the text scale) it first drops the
/// source chip, then the volume slider, and finally stacks into a column with
/// the buttons in a `Wrap`. With text above 1.3 the times go under the wave.
class ModernMiniBar extends StatelessWidget {
  const ModernMiniBar({
    super.key,
    required this.state,
    required this.actions,
    this.upNext = const [],
    this.reasons = const {},
    this.onUpNext,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;

  /// Upcoming tracks for «el hilo» (the capsules above and the look-ahead
  /// waves). Empty hides both.
  final List<Track> upNext;

  /// Why the DJ queued each upcoming track, by track id.
  final Map<String, String> reasons;
  final ValueChanged<Track>? onUpNext;

  static const double _padH = 16;

  /// Board width of the floating capsule, side padding included.
  static const double _maxWidth = 1160 + 2 * _padH;
  static const double _cover = 46;

  /// Content inset of the capsule: 20 px of padding plus the border.
  static const double _inset = 21;

  /// Fixed cluster widths of the control row.
  static const double _transportWidth = 4 * 44 + 52 + 12;
  static const double _gutter = 16;

  /// Least side width that fits the utilities, the slider and the chip.
  static const double _sideBase = 204, _sideSlider = 300, _sideChip = 340;

  /// Capsules need room next to the current track.
  static const double _capsulesFrom = 860;

  @override
  Widget build(BuildContext context) {
    final track = state.track;
    if (track == null) return const SizedBox.shrink();
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_padH, 8, _padH, 18),
          child: LayoutBuilder(
            builder: (context, box) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (box.maxWidth >= _capsulesFrom)
                  ModernUpNextRow(
                    tracks: upNext,
                    subtitles: reasons,
                    onTap: onUpNext,
                    floating: true,
                  ),
                _capsule(context, box.maxWidth - 2 * _inset),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _capsule(BuildContext context, double inner) {
    final c = Cristal.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final side = (inner / scale - _transportWidth - 2 * _gutter) / 2;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(state.cornerRadius ?? 30),
        boxShadow: [
          BoxShadow(
            color: c.pillShadow,
            blurRadius: 50,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: ModernGlass(
        radius: state.cornerRadius ?? 30,
        // The floating capsule keeps its own fill.
        fill: c.pill,
        borderColor: c.pillBorder,
        clip: true,
        child: ModernCoverColor(
          track: state.track,
          builder: (context, cover) => CustomPaint(
            painter: _CapsuleAura(
              (cover ?? kModernAuraWarm).withValues(alpha: .2),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _inset,
                vertical: 10,
              ),
              child: side < _sideBase
                  ? _compact(context, scale)
                  : _wide(context, scale, inner, side),
            ),
          ),
        ),
      ),
    );
  }

  // --- Layouts ----------------------------------------------------------------

  Widget _wide(BuildContext context, double scale, double inner, double side) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _waveRow(context, scale, inner),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                Expanded(child: _trackZone(context, chip: side >= _sideChip)),
                const SizedBox(width: _gutter),
                _transport(context),
                const SizedBox(width: _gutter),
                Expanded(
                  child: Semantics(
                    container: true,
                    explicitChildNodes: true,
                    label: 'Controles del reproductor',
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: _buttons(
                          context,
                          slider: side >= _sideSlider,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  /// Time, progress wave and, when there is an up-next list, the faint waves
  /// of the next tracks aligned under their capsules.
  Widget _waveRow(BuildContext context, double scale, double inner) {
    final next = upNext.take(kModernUpNextMax).toList();
    final current = _waveLine(context, scale, wrapBelow: false);
    if (next.isEmpty || inner + 2 * _inset < _capsulesFrom) return current;
    const gap = 8.0;
    final share = inner * kModernCurrentFlex / 100;
    final slot = (inner - share - gap * kModernUpNextMax) / kModernUpNextMax;
    return Row(
      children: [
        SizedBox(width: share, child: current),
        for (final t in next) ...[
          const SizedBox(width: gap),
          SizedBox(
            width: slot,
            child: ExcludeSemantics(
              child: ModernNextWave(seed: t.id, bars: 34),
            ),
          ),
        ],
      ],
    );
  }

  Widget _compact(BuildContext context, double scale) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _trackZone(context, chip: false),
      const SizedBox(height: 8),
      _waveLine(context, scale, wrapBelow: true),
      const SizedBox(height: 4),
      Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'Controles del reproductor',
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [_transport(context), ..._buttons(context, slider: false)],
        ),
      ),
    ],
  );

  // --- Track ------------------------------------------------------------------

  Widget _trackZone(BuildContext context, {required bool chip}) {
    final track = state.track!;
    final art = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      layoutBuilder: (current, previous) =>
          Stack(alignment: Alignment.center, children: [...previous, ?current]),
      child: Artwork(
        key: ValueKey(track.id),
        track: track,
        size: _cover,
        artworkContext: ArtworkContext.thumbnail,
        radius: _cover / 2,
      ),
    );
    final signal = state.signal;
    return Row(
      children: [
        Flexible(
          child: MiniPlayerInfoTap(
            actions: actions,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(dimension: _cover, child: art),
                const SizedBox(width: 12),
                Flexible(
                  child: ModernMiniText(
                    state: state,
                    actions: actions,
                    titleSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        MiniDownloadButton(
          state: state,
          actions: actions,
          color: Cristal.of(context).text2,
        ),
        _heart(context),
        if (chip && signal != null) ...[
          const SizedBox(width: 10),
          _SignalChip(signal),
        ],
      ],
    );
  }

  Widget _heart(BuildContext context) {
    final c = Cristal.of(context);
    return ModernMiniSwitch(
      value: state.liked,
      child: ModernBarButton(
        key: ValueKey(state.liked),
        tip: state.liked ? 'Quitar de favoritos' : 'Añadir a favoritos',
        onTap: actions.toggleLike,
        glyph: state.liked ? ModernGlyphs.heartFilled : ModernGlyphs.heart,
        color: state.liked ? c.like : null,
        size: 20,
        width: 44,
      ),
    );
  }

  // --- Wave -------------------------------------------------------------------

  Widget _waveLine(
    BuildContext context,
    double scale, {
    required bool wrapBelow,
  }) {
    final c = Cristal.of(context);
    final known = state.duration > Duration.zero;
    final elapsed = miniClock(known ? state.elapsed : Duration.zero);
    final total = known ? miniClock(state.duration) : '--:--';
    final style = Cristal.mono(12, color: c.text2, tracking: 0, height: 1);
    Widget time(String text, {required bool label}) {
      Widget t = Text(text, maxLines: 1, style: style);
      t = label
          ? Semantics(
              label: 'Tiempo: $elapsed de $total',
              excludeSemantics: true,
              child: t,
            )
          : ExcludeSemantics(child: t);
      return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: t);
    }

    final wave = ModernWaveSeekBar(
      progress: state.progress,
      seed: state.track!.id,
      height: 24,
      barWidth: 2,
      gap: 2,
      thread: true,
      onSeek: state.canSeek ? actions.seek : null,
    );
    if (scale > 1.3 && wrapBelow) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          wave,
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [time(elapsed, label: true), time(total, label: false)],
          ),
        ],
      );
    }
    return Row(
      children: [
        time(elapsed, label: true),
        const SizedBox(width: 10),
        Expanded(child: wave),
        const SizedBox(width: 10),
        time(total, label: false),
      ],
    );
  }

  // --- Transport --------------------------------------------------------------

  Widget _transport(BuildContext context) {
    final c = Cristal.of(context);
    final play = ModernMiniPress(
      enabled: state.canTogglePlay,
      child: IconButton(
        tooltip: state.buffering
            ? 'Cargando'
            : state.isPlaying
            ? 'Pausar'
            : 'Reproducir',
        onPressed: state.canTogglePlay ? actions.togglePlay : null,
        style: IconButton.styleFrom(
          backgroundColor: c.accent,
          disabledBackgroundColor: c.accent.withValues(alpha: .38),
          foregroundColor: c.onAccent,
          disabledForegroundColor: c.onAccent,
          fixedSize: const Size.square(52),
          minimumSize: const Size.square(52),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
        ),
        icon: state.buffering
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: c.onAccent,
                ),
              )
            : ModernMiniSwitch(
                value: state.isPlaying,
                child: ModernGlyph(
                  state.isPlaying ? ModernGlyphs.pause : ModernGlyphs.play,
                  key: ValueKey(state.isPlaying),
                  size: 22,
                  color: c.onAccent,
                ),
              ),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ModernBarButton(
          tip: state.shuffle ? 'Aleatorio (activado)' : 'Aleatorio',
          glyph: ModernGlyphs.shuffle,
          size: 18,
          width: 44,
          active: state.shuffle,
          onTap: state.canShuffle ? actions.toggleShuffle : null,
        ),
        ModernBarButton(
          tip: state.previousLabel(),
          glyph: ModernGlyphs.previous,
          size: 20,
          width: 44,
          onTap: state.hasPrevious ? actions.previous : null,
        ),
        const SizedBox(width: 6),
        play,
        const SizedBox(width: 6),
        if (state.jamVoteSkip)
          IconButton(
            tooltip: state.nextLabel(),
            onPressed: state.hasNext ? actions.next : null,
            style: _iconStyle(),
            color: c.text2,
            icon: const Icon(Icons.how_to_vote_outlined, size: 20),
          )
        else
          ModernBarButton(
            tip: state.nextLabel(),
            glyph: ModernGlyphs.next,
            size: 20,
            width: 44,
            onTap: state.hasNext ? actions.next : null,
          ),
        ModernBarButton(
          tip: switch (state.repeat) {
            RepeatMode.off => 'Repetir',
            RepeatMode.all => 'Repetir (toda la cola)',
            RepeatMode.one => 'Repetir (una canción)',
          },
          glyph: ModernGlyphs.repeat,
          size: 18,
          width: 44,
          active: state.repeat != RepeatMode.off,
          badge: state.repeat == RepeatMode.one ? '1' : null,
          onTap: state.canRepeat ? actions.cycleRepeat : null,
        ),
      ],
    );
  }

  // --- Utilities --------------------------------------------------------------

  List<Widget> _buttons(BuildContext context, {required bool slider}) {
    final c = Cristal.of(context);
    final eqTip = !state.equalizerAvailable
        ? state.equalizerUnavailableReason == null
              ? 'Ecualizador no disponible en este reproductor'
              : 'Ecualizador no disponible: ${state.equalizerUnavailableReason}'
        : 'Ecualizador${state.equalizerActive ? ' (activo)' : ''}';
    final queueTip = state.hasQueue
        ? 'Abrir cola (${state.queueLength})'
        : 'Abrir cola';
    return [
      ModernBarButton(
        tip: 'Letras',
        glyph: ModernGlyphs.lyrics,
        onTap: state.lyricsAvailable ? actions.openLyrics : null,
      ),
      ModernBarButton(
        tip: queueTip,
        glyph: ModernGlyphs.queue,
        onTap: actions.openQueue,
      ),
      ModernBarButton(
        tip: eqTip,
        glyph: ModernGlyphs.equalizer,
        active: state.equalizerAvailable && state.equalizerActive,
        onTap: state.equalizerAvailable ? actions.openEqualizer : null,
      ),
      if (actions.openJam case final openJam?)
        ModernBarButton(
          tip: 'Dispositivo y Jam',
          glyph: ModernGlyphs.devices,
          onTap: openJam,
        ),
      const SizedBox(width: 6),
      ModernBarButton(
        tip: state.muted ? 'Quitar silencio' : 'Silenciar',
        glyph: state.muted ? ModernGlyphs.volumeOff : ModernGlyphs.volume,
        size: 18,
        width: 30,
        color: c.text2,
        onTap: state.canSetVolume ? actions.toggleMute : null,
      ),
      if (slider) _VolumeLine(state: state, actions: actions),
    ];
  }

  static ButtonStyle _iconStyle() => IconButton.styleFrom(
    fixedSize: const Size.square(44),
    minimumSize: const Size.square(44),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

/// Source of the audio (`Opus, YouTube`), mint on its soft fill.
class _SignalChip extends StatelessWidget {
  const _SignalChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.signal.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Text(
          label,
          maxLines: 1,
          style: Cristal.mono(12, color: c.signal, tracking: 0, height: 1),
        ),
      ),
    );
  }
}

/// Warm glow at the bottom left of the capsule.
class _CapsuleAura extends CustomPainter {
  _CapsuleAura(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => paintModernAuraBlob(
    canvas,
    size,
    const ModernAuraBlob(.08, 1, 360, 120, .75),
    color,
  );

  @override
  bool shouldRepaint(_CapsuleAura old) => old.color != color;
}

/// Board volume slider: 88 px, accent fill and thumb.
class _VolumeLine extends StatelessWidget {
  const _VolumeLine({required this.state, required this.actions});

  final MiniPlayerState state;
  final MiniPlayerActions actions;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return SizedBox(
      width: 88,
      height: 44,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 6,
          padding: EdgeInsets.zero,
          activeTrackColor: c.accent,
          inactiveTrackColor: c.text3.withValues(alpha: .35),
          thumbColor: c.accent,
          overlayColor: c.accent.withValues(alpha: .12),
          thumbShape: const RoundSliderThumbShape(
            enabledThumbRadius: 7,
            elevation: 0,
            pressedElevation: 0,
          ),
          overlayShape: SliderComponentShape.noOverlay,
        ),
        child: Slider(
          semanticFormatterCallback: (value) =>
              'Volumen ${(value * 100).round()} por ciento',
          value: state.volume.clamp(0.0, 1.0),
          onChanged: state.canSetVolume ? actions.setVolume : null,
        ),
      ),
    );
  }
}
