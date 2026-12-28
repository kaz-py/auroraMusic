/// Chrome for the immersive artist/lyrics mode: top bar, progress and playback
/// controls.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/lyrics/presentation/lyrics_skin.dart';
import 'package:aurora_music/shared/widgets/blurred_cover_backdrop.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';

LyricsSkin _skin(BuildContext context) => lyricsSkinFor(themeKindOf(context));

/// Top bar: drag area (the window has no frame), exit the mode and, on Windows,
/// minimize / maximize / close the window.
class ArtistModeTopBar extends StatelessWidget {
  const ArtistModeTopBar({
    super.key,
    required this.tone,
    required this.compact,
    required this.fullscreen,
    required this.canCopy,
    required this.onCopy,
    required this.onExit,
    required this.onToggleFullscreen,
    required this.onExitFullscreen,
    required this.onMaximize,
  });

  final CoverTone tone;
  final bool compact;
  final bool fullscreen;
  final bool canCopy;
  final VoidCallback onCopy;
  final VoidCallback onExit;
  final VoidCallback onToggleFullscreen;
  final VoidCallback onExitFullscreen;
  final VoidCallback onMaximize;

  @override
  Widget build(BuildContext context) {
    ButtonStyle style() =>
        _skin(context).iconButtonStyle?.call(tone) ??
        IconButton.styleFrom(
          minimumSize: const Size.square(44),
          fixedSize: const Size.square(44),
          padding: EdgeInsets.zero,
        );
    ButtonStyle top({required bool copy}) =>
        _skin(context).topButtonStyle?.call(tone, copy: copy) ?? style();
    return Row(
      children: [
        // The exit label is long on wide skins: let it shrink so the top bar
        // never overflows in a narrow window (or next to the window controls).
        Flexible(child: _exit(context)),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Copiar letra',
          icon: const Icon(Icons.copy_rounded),
          onPressed: canCopy ? onCopy : null,
          style: top(copy: true),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: fullscreen
                ? null
                : (_) => WindowControls.invoke('drag'),
            onDoubleTap: fullscreen ? onExitFullscreen : onMaximize,
            child: const SizedBox(height: 44),
          ),
        ),
        if (WindowControls.fullscreenSupported)
          IconButton(
            tooltip: fullscreen
                ? 'Salir de pantalla completa'
                : 'Pantalla completa',
            onPressed: onToggleFullscreen,
            icon: Icon(
              fullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
            ),
            style: top(copy: false),
          ),
        if (WindowControls.supported) ...[
          // A narrow window cannot fit every button: minimize and maximize make
          // room for copy, fullscreen and close.
          if (!compact) ...[
            IconButton(
              tooltip: 'Minimizar',
              onPressed: () => WindowControls.invoke('minimize'),
              icon: const Icon(Icons.remove_rounded),
              style: top(copy: false),
            ),
            if (!fullscreen)
              IconButton(
                tooltip: 'Maximizar o restaurar',
                onPressed: () => WindowControls.invoke('maximize'),
                icon: const Icon(Icons.crop_square_rounded, size: 20),
                style: top(copy: false),
              ),
          ],
          IconButton(
            tooltip: 'Cerrar la ventana',
            onPressed: () => WindowControls.invoke('close'),
            icon: const Icon(Icons.close_rounded),
            style: top(copy: false),
          ),
        ],
      ],
    );
  }

  /// Exit button: text and arrow at the top left, where "back" is expected (a
  /// lone icon is not clear). Esc does the same.
  Widget _exit(BuildContext context) {
    final custom = _skin(context).exitButton;
    if (custom != null) {
      return Tooltip(
        message: 'Salir del modo letra',
        child: Semantics(
          button: true,
          label: 'Salir del modo letra',
          excludeSemantics: true,
          child: custom(
            context,
            LyricsExitArgs(tone: tone, compact: compact, onPressed: onExit),
          ),
        ),
      );
    }
    return _classicExit(context);
  }

  Widget _classicExit(BuildContext context) => Tooltip(
    message: 'Salir del modo letra',
    child: Semantics(
      button: true,
      label: 'Salir del modo letra',
      excludeSemantics: true,
      child: Material(
        color: tone.foreground.withValues(alpha: .16),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onExit,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.arrow_back_rounded,
                    size: 20,
                    color: tone.foreground,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      compact ? 'Salir' : 'Salir del modo letra',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tone.foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Cover progress with seek support (internal drag state).
class ArtistModeProgress extends StatefulWidget {
  const ArtistModeProgress({
    super.key,
    required this.state,
    required this.actions,
    required this.tone,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final CoverTone tone;

  @override
  State<ArtistModeProgress> createState() => _ArtistModeProgressState();
}

class _ArtistModeProgressState extends State<ArtistModeProgress> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final actions = widget.actions;
    final tone = widget.tone;
    final value = (_drag ?? state.progress).clamp(0.0, 1.0);
    final shown = state.duration * value;
    final custom = _skin(context).progress;
    if (custom != null) {
      return custom(
        context,
        LyricsProgressArgs(
          tone: tone,
          value: value,
          position: shown,
          duration: state.duration,
          canSeek: state.canSeek,
          trackId: state.track?.id ?? '',
          onChanged: state.canSeek ? (v) => setState(() => _drag = v) : null,
          onChangeEnd: state.canSeek
              ? (v) {
                  setState(() => _drag = null);
                  actions.seek(v);
                }
              : null,
        ),
      );
    }
    final small = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: tone.secondary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          Text(miniClock(shown), style: small),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: tone.foreground,
                inactiveTrackColor: tone.foreground.withValues(alpha: .3),
                thumbColor: tone.foreground,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                semanticFormatterCallback: (_) =>
                    'Posición ${miniClock(shown)}',
                value: value,
                onChanged: state.canSeek
                    ? (v) => setState(() => _drag = v)
                    : null,
                onChangeEnd: state.canSeek
                    ? (v) {
                        setState(() => _drag = null);
                        actions.seek(v);
                      }
                    : null,
              ),
            ),
          ),
          Text(
            state.duration > Duration.zero
                ? miniClock(state.duration)
                : '--:--',
            style: small,
          ),
        ],
      ),
    );
  }
}

class ArtistModeControls extends StatelessWidget {
  const ArtistModeControls({
    super.key,
    required this.controller,
    required this.state,
    required this.actions,
    required this.tone,
  });

  final AppController controller;
  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final CoverTone tone;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final skin = _skin(context);
    ButtonStyle style() =>
        skin.iconButtonStyle?.call(tone) ??
        IconButton.styleFrom(
          fixedSize: const Size.square(48),
          minimumSize: const Size.square(48),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        );
    Color control(bool active) =>
        skin.controlIconColor?.call(tone, active: active) ??
        (active ? tone.foreground : tone.secondary);
    final ink = tone.foreground.computeLuminance() > .5
        ? const Color(0xff151312)
        : const Color(0xfffffaf5);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Aleatorio',
          isSelected: c.shuffle,
          onPressed: () => c.setShuffle(!c.shuffle),
          style: style(),
          icon: Icon(Icons.shuffle_rounded, color: control(c.shuffle)),
        ),
        IconButton(
          tooltip: state.previousLabel(),
          onPressed: state.hasPrevious ? actions.previous : null,
          style: style(),
          icon: const Icon(Icons.skip_previous_rounded, size: 28),
        ),
        if (skin.playButton != null)
          skin.playButton!(
            context,
            LyricsPlayArgs(
              tone: tone,
              playing: state.isPlaying,
              buffering: state.buffering,
              onPressed: state.canTogglePlay ? actions.togglePlay : null,
              tooltip: state.buffering
                  ? 'Cargando'
                  : state.isPlaying
                  ? 'Pausar'
                  : 'Reproducir',
            ),
          )
        else
          IconButton.filled(
            tooltip: state.buffering
                ? 'Cargando'
                : state.isPlaying
                ? 'Pausar'
                : 'Reproducir',
            onPressed: state.canTogglePlay ? actions.togglePlay : null,
            style: IconButton.styleFrom(
              backgroundColor: tone.foreground,
              foregroundColor: ink,
              disabledBackgroundColor: tone.foreground.withValues(alpha: .38),
              fixedSize: const Size.square(52),
              minimumSize: const Size.square(52),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: state.buffering
                ? SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: ink,
                    ),
                  )
                : Icon(
                    state.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 30,
                  ),
          ),
        IconButton(
          tooltip: state.nextLabel(),
          onPressed: state.hasNext ? actions.next : null,
          style: style(),
          icon: Icon(
            state.jamVoteSkip
                ? Icons.how_to_vote_outlined
                : Icons.skip_next_rounded,
            size: 28,
          ),
        ),
        IconButton(
          tooltip: 'Repetir',
          isSelected: c.repeat != RepeatMode.off,
          onPressed: c.cycleRepeat,
          style: style(),
          icon: Icon(
            c.repeat == RepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            color: control(c.repeat != RepeatMode.off),
          ),
        ),
      ],
    );
  }
}
