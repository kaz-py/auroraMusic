import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';
import 'package:aurora_music/features/studio/presentation/studio_theme.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_browser.dart';
import 'package:aurora_music/features/studio/presentation/studio_deck_panel.dart';
import 'package:aurora_music/features/studio/presentation/studio_mixer_center.dart';
import 'package:aurora_music/features/studio/presentation/studio_skin.dart';

/// Live two-deck mixer screen.
///
/// The page owns the controller lifetime (created through [createController] so
/// tests can inject a fake backend) and only polls while it is mounted.
class StudioPage extends StatefulWidget {
  const StudioPage({
    super.key,
    required this.createController,
    required this.library,
    this.search,
    this.onClose,
    this.playlists,
  });

  final StudioController Function() createController;
  final List<Track> Function() library;
  final Future<List<Track>> Function(String query)? search;
  final VoidCallback? onClose;
  final List<MusicPlaylist> Function()? playlists;

  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  late final StudioController _studio;
  final _keyboardFocus = FocusNode(debugLabel: 'studio-keyboard');
  final _searchFocus = FocusNode(debugLabel: 'studio-search');

  @override
  void initState() {
    super.initState();
    _studio = widget.createController();
    _studio.setVisible(true);
    unawaited(_studio.enter());
  }

  @override
  void dispose() {
    _studio.setVisible(false);
    _studio.dispose();
    _keyboardFocus.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _requestClose() async {
    if (_studio.isRecording) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          key: const ValueKey('studio-record-confirm'),
          title: const Text('Grabación en curso'),
          content: const Text(
            'Si sales del Studio se detendrá la grabación y se guardará el '
            'archivo. ¿Quieres salir igualmente?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Seguir grabando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Detener y salir'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _studio.exit();
    if (mounted) widget.onClose?.call();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_searchFocus.hasFocus) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      _studio.togglePlay(MixerDeck.a);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _studio.togglePlay(MixerDeck.b);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _studio.nudgeCrossfader(-StudioController.crossfaderStep);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _studio.nudgeCrossfader(StudioController.crossfaderStep);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyQ) {
      _studio.setCue(MixerDeck.a);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyW) {
      _studio.setCue(MixerDeck.b);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) =>
      studioThemes[themeKindOf(context)]!.buildPage(
        context,
        StudioPageData(
          createController: widget.createController,
          library: widget.library,
          search: widget.search,
          onClose: widget.onClose,
          studio: _studio,
          buildDefault: _buildDefault,
          requestClose: _requestClose,
          onKey: _onKey,
          keyboardFocus: _keyboardFocus,
          searchFocus: _searchFocus,
          playlists: widget.playlists,
        ),
      );

  /// The shared layout every theme starts from.
  Widget _buildDefault(BuildContext context) => Focus(
    autofocus: true,
    focusNode: _keyboardFocus,
    onKeyEvent: _onKey,
    child: ListenableBuilder(
      listenable: _studio,
      builder: (context, _) {
        final skin = StudioSkin.of(context);
        final colors = Theme.of(context).colorScheme;
        return ColoredBox(
          color: colors.surface,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(skin),
                if (_studio.error != null) ...[
                  const SizedBox(height: 8),
                  _errorBanner(skin),
                ],
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 980;
                    final centerWidth = constraints.maxWidth >= 1280
                        ? 300.0
                        : 240.0;
                    final deckA = StudioDeckPanel(
                      controller: _studio,
                      deck: MixerDeck.a,
                      skin: skin,
                    );
                    final deckB = StudioDeckPanel(
                      controller: _studio,
                      deck: MixerDeck.b,
                      skin: skin,
                    );
                    final center = StudioMixerCenter(
                      controller: _studio,
                      skin: skin,
                    );
                    if (!wide) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          deckA,
                          const SizedBox(height: 12),
                          center,
                          const SizedBox(height: 12),
                          deckB,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: deckA),
                        const SizedBox(width: 12),
                        SizedBox(width: centerWidth, child: center),
                        const SizedBox(width: 12),
                        Expanded(child: deckB),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 210,
                  child: StudioBrowser(
                    controller: _studio,
                    library: widget.library,
                    search: widget.search,
                    skin: skin,
                    searchFocus: _searchFocus,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _header(StudioSkin skin) => Row(
    children: [
      Icon(Icons.graphic_eq, color: skin.accent, size: 26),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Studio', style: skin.title(24)),
            Text(
              _studio.starting
                  ? 'Abriendo la salida de audio…'
                  : _studio.active
                  ? 'Mezcla en directo · solo este equipo'
                  : 'El mezclador está cerrado',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: skin.label(11),
            ),
          ],
        ),
      ),
      if (_studio.isRecording)
        Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: skin.live,
            borderRadius: skin.radius,
          ),
          child: Text(
            'REC',
            style: skin.label(9, weight: FontWeight.w800, color: skin.onAccent),
          ),
        ),
      if (widget.onClose != null)
        IconButton(
          key: const ValueKey('studio-exit'),
          tooltip: 'Salir del Studio',
          onPressed: _requestClose,
          icon: Icon(Icons.close, color: skin.ink),
        ),
    ],
  );

  Widget _errorBanner(StudioSkin skin) => Container(
    key: const ValueKey('studio-error'),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: skin.live.withValues(alpha: .12),
      border: Border.all(color: skin.live),
      borderRadius: skin.radius,
    ),
    child: Row(
      children: [
        Icon(Icons.error_outline, size: 18, color: skin.live),
        const SizedBox(width: 8),
        Expanded(
          child: Text(_studio.error!, style: skin.label(11, color: skin.ink)),
        ),
      ],
    ),
  );
}
