/// Modern Studio board: header, deck A, mix, deck B and the load library.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_deck.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_library.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_mix.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';

/// Width from which the three columns sit side by side.
const _columnsWidth = 940.0;
const _mixWidth = 280.0;
const _gap = 18.0;
const _libraryHeight = 240.0;
const _stackedLibraryHeight = 380.0;

class ModernStudioPage extends StatelessWidget {
  const ModernStudioPage({super.key, required this.data});

  final StudioPageData data;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    focusNode: data.keyboardFocus,
    onKeyEvent: data.onKey,
    child: ListenableBuilder(
      listenable: data.studio,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth >= 700 ? 32.0 : 14.0;
          final wide = box.maxWidth - side * 2 >= _columnsWidth;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(side, 12, side, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(context),
                if (data.studio.error != null) ...[
                  const SizedBox(height: 8),
                  _errorBanner(context),
                ],
                const SizedBox(height: 12),
                _columns(wide),
                const SizedBox(height: 12),
                SizedBox(
                  height: wide ? _libraryHeight : _stackedLibraryHeight,
                  child: ModernStudioLibrary(data: data),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _columns(bool wide) {
    final a = ModernStudioDeck(data: data, deck: MixerDeck.a);
    final b = ModernStudioDeck(data: data, deck: MixerDeck.b);
    final mix = ModernStudioMix(controller: data.studio, fill: wide);
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          a,
          const SizedBox(height: _gap),
          mix,
          const SizedBox(height: _gap),
          b,
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: _gap),
          SizedBox(width: _mixWidth, child: mix),
          const SizedBox(width: _gap),
          Expanded(child: b),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final c = Cristal.of(context);
    final studio = data.studio;
    final subtitle = studio.starting
        ? 'Abriendo la salida de audio…'
        : studio.active
        ? 'Sesión local · 2 decks · solo este equipo'
        : 'El mezclador está cerrado';
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Studio',
                style: Cristal.ui(34, weight: 800, color: c.text, height: 1.1),
              ),
              if (studio.active)
                ModernStudioBadge(label: 'En vivo', color: c.accent),
              Text(
                subtitle,
                style: Cristal.ui(13, weight: 500, color: c.text2),
              ),
            ],
          ),
        ),
        if (data.onClose != null) ...[
          const SizedBox(width: 12),
          ModernOutlineButton(
            key: const ValueKey('studio-exit'),
            label: 'Salir del Studio',
            icon: Icons.music_note_rounded,
            height: 34,
            radius: 10,
            fontSize: 14,
            iconOnly: MediaQuery.sizeOf(context).width < 520,
            onPressed: data.requestClose,
          ),
        ],
      ],
    );
  }

  Widget _errorBanner(BuildContext context) {
    final c = Cristal.of(context);
    return Container(
      key: const ValueKey('studio-error'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: c.like),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: c.like),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              data.studio.error!,
              style: Cristal.ui(13, color: c.text),
            ),
          ),
        ],
      ),
    );
  }
}
