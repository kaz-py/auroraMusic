import 'package:flutter/material.dart';

import 'package:aurora_music/features/dj/presentation/dj_discovery_page_data.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/modern_dj_candidates.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/modern_dj_cold_start.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/modern_dj_personalize.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/modern_dj_taste.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/modern_dj_now.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/modern_dj_vetoes.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/widgets/spotify_import_entry.dart';

/// Content widths from which the board columns sit side by side.
const _threeColumns = 1100.0;
const _twoColumns = 760.0;

/// Board heights of the veto panel and the cold start card.
const _vetoesHeight = 595.0;
const _coldStartHeight = 546.0;

/// Page height taken by the padding and the heading above the columns.
const _headingHeight = 120.0;

class ModernDjPage extends StatefulWidget {
  const ModernDjPage({super.key, required this.data});
  final DjDiscoveryPageData data;

  @override
  State<ModernDjPage> createState() => _ModernDjPageState();
}

class _ModernDjPageState extends State<ModernDjPage> {
  bool _vetoesOpen = true;

  /// View picked by the listener; null follows the profile.
  bool? _cold;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.data.controller,
    builder: (context, _) {
      final c = widget.data.controller;
      final cold = _cold ?? c.djNeedsColdStart;
      double stretch(double board, double page) =>
          (page - _headingHeight).clamp(0.0, board);
      return SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) => ListView(
            padding: modernPagePadding(box.maxWidth),
            children: [
              ModernPageTitle(
                title: 'Tu DJ',
                subtitle: cold
                    ? 'Todavía no hay historial suficiente. Elegí con qué '
                          'arrancar y el DJ aprende sobre la marcha.'
                    : 'Tu gusto manda el orden. YouTube y FMTracker sólo traen '
                          'candidatos.',
                actions: [
                  ModernSegmented(
                    labels: const ['Con historial', 'Arranque en frío'],
                    selected: cold ? 1 : 0,
                    onSelect: (i) => setState(() => _cold = i == 1),
                  ),
                  ...cold ? _coldActions(context) : _actions(context),
                ],
              ),
              const SizedBox(height: 16),
              if (cold)
                ModernDjColdStart(
                  controller: c,
                  minHeight: box.maxWidth < 700
                      ? 0
                      : stretch(_coldStartHeight, box.maxHeight),
                  onSkip: () => setState(() => _cold = false),
                  onApplied: () => setState(() => _cold = false),
                )
              else
                _columns(
                  box.maxWidth - (box.maxWidth >= 700 ? 96 : 32),
                  stretch(_vetoesHeight, box.maxHeight),
                ),
            ],
          ),
        ),
      );
    },
  );

  List<Widget> _coldActions(BuildContext context) => [
    ModernOutlineButton(
      label: 'Importar de Spotify',
      icon: Icons.file_upload_outlined,
      primary: true,
      radius: 22,
      onPressed: () => showSpotifyImportDialog(context, widget.data.controller),
    ),
  ];

  List<Widget> _actions(BuildContext context) {
    final c = widget.data.controller;
    final pal = Cristal.of(context);
    return [
      MergeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: c.personalDjIncludeDiscovery,
              onChanged: c.setPersonalDjIncludeDiscovery,
              activeThumbColor: pal.accent,
              inactiveThumbColor: pal.text2,
              activeTrackColor: Colors.transparent,
              inactiveTrackColor: Colors.transparent,
              trackOutlineColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? pal.accent
                    : pal.border,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Novedades de YouTube',
                style: Cristal.ui(13, color: pal.text),
              ),
            ),
          ],
        ),
      ),
      ModernOutlineButton(
        label: 'Actualizar',
        icon: Icons.refresh,
        radius: 22,
        onPressed: c.discoveringRecommendations
            ? null
            : c.refreshRecommendations,
      ),
      if (!_vetoesOpen)
        ModernOutlineButton(
          label: 'Mostrar vetos',
          icon: Icons.view_sidebar_outlined,
          onPressed: () => setState(() => _vetoesOpen = true),
        ),
    ];
  }

  Widget _columns(double width, double panelHeight) {
    final c = widget.data.controller;
    final profile = Column(
      children: [
        ModernDjNow(controller: c, onOpenPlayer: widget.data.onOpenPlayer),
        const SizedBox(height: 12),
        ModernDjTaste(controller: c),
        ModernDjPersonalize(controller: c),
      ],
    );
    final candidates = ModernDjCandidates(
      controller: c,
      onSearch: widget.data.onSearch,
    );
    final vetoes = ModernDjVetoes(
      controller: c,
      minHeight: width >= _threeColumns ? panelHeight : 0,
      onHide: () => setState(() => _vetoesOpen = false),
    );
    if (width < _twoColumns) {
      return Column(
        children: [
          profile,
          const SizedBox(height: 24),
          candidates,
          if (_vetoesOpen) ...[const SizedBox(height: 24), vetoes],
        ],
      );
    }
    final wide = width >= _threeColumns;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: wide ? 360 : 300, child: profile),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            children: [
              candidates,
              if (!wide && _vetoesOpen) ...[const SizedBox(height: 24), vetoes],
            ],
          ),
        ),
        if (wide && _vetoesOpen) ...[
          const SizedBox(width: 24),
          SizedBox(width: 300, child: vetoes),
        ],
      ],
    );
  }
}
