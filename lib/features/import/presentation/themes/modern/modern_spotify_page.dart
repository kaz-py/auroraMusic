/// Modern «Importar de Spotify» board: how to import on the left, the result
/// on the right. Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/modern_spotify_parts.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/modern_spotify_result.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/modern_spotify_sources.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Width from which the result sits beside the steps.
const _columnsWidth = 880.0;
const _asideWidth = 360.0;
const _bodyHeight = 546.0;
const _gap = 24.0;

class ModernSpotifyPage extends StatefulWidget {
  const ModernSpotifyPage({super.key, required this.data});

  final SpotifyImportPageData data;

  @override
  State<ModernSpotifyPage> createState() => _ModernSpotifyPageState();
}

class _ModernSpotifyPageState extends State<ModernSpotifyPage> {
  bool _showResult = true;

  /// Selected method; kept here so it survives the layout changing width.
  bool _byLink = false;

  /// The page leads to the library; as a dialog it just closes.
  void _leave() {
    final open = widget.data.onOpenLibrary;
    open == null ? Navigator.maybePop(context) : open();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.data.controller, widget.data.flow]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth >= 700 ? 48.0 : 14.0;
        final wide = box.maxWidth - side * 2 >= _columnsWidth;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            side,
            wide ? 24 : 16,
            side,
            wide ? kModernPlayerClearance : 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context),
              const SizedBox(height: 16),
              _body(wide),
            ],
          ),
        );
      },
    ),
  );

  Widget _body(bool wide) {
    final sources = ModernSpotifySources(
      data: widget.data,
      fill: wide,
      byLink: _byLink,
      onMethod: (byLink) => setState(() => _byLink = byLink),
    );
    final result = ModernSpotifyResult(
      data: widget.data,
      fill: wide,
      onHide: () => setState(() => _showResult = false),
      onViewImported: _leave,
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sources,
          if (_showResult) ...[const SizedBox(height: _gap), result],
        ],
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _bodyHeight),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: sources),
            if (_showResult) ...[
              const SizedBox(width: _gap),
              SizedBox(width: _asideWidth, child: result),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final c = Cristal.of(context);
    final inShell = widget.data.onOpenLibrary != null;
    final buttonHeight = modernSpotifyControlHeight(context, 44);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 12,
      runSpacing: 10,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Importar de Spotify',
              style: Cristal.ui(
                // The board is desktop only; phones keep it on one line.
                MediaQuery.sizeOf(context).width < 600 ? 30 : 42,
                weight: 800,
                color: c.text,
                height: 1,
                tracking: -.03,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tus Me gusta, sin iniciar sesión en Spotify. Un archivo o una '
              'lista pública.',
              style: Cristal.ui(15, weight: 500, color: c.text2, height: 1.4),
            ),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            ModernSpotifyBadge(
              label: 'Sin cuenta de Spotify',
              icon: Icons.lock_outline_rounded,
              color: c.signal,
            ),
            if (!_showResult)
              ModernOutlineButton(
                label: 'Mostrar resultado',
                icon: Icons.view_sidebar_outlined,
                height: buttonHeight,
                onPressed: () => setState(() => _showResult = true),
              ),
            TextButton.icon(
              onPressed: _leave,
              style: TextButton.styleFrom(
                foregroundColor: c.text2,
                minimumSize: Size(0, buttonHeight),
                visualDensity: VisualDensity.standard,
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              icon: Icon(
                inShell ? Icons.arrow_back_rounded : Icons.close_rounded,
                size: 18,
              ),
              label: Text(
                inShell ? 'Biblioteca' : 'Cerrar',
                style: Cristal.ui(15, weight: 700, color: c.text2),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
