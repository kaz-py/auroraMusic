import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/presentation/dj_filters_panel.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Chips shown before «Ver todos».
const _inlineOptions = 5;

enum _Kind {
  artists('Artistas'),
  genres('Géneros'),
  songs('Canciones');

  const _Kind(this.label);
  final String label;
}

/// «Personalizar»: pick artists, genres or songs, then apply them as filters.
class ModernDjPersonalize extends StatefulWidget {
  const ModernDjPersonalize({super.key, required this.controller});
  final AppController controller;

  @override
  State<ModernDjPersonalize> createState() => _ModernDjPersonalizeState();
}

class _ModernDjPersonalizeState extends State<ModernDjPersonalize> {
  _Kind _tab = _Kind.artists;

  /// Selections not applied yet.
  final _pending = <_Kind, List<String>>{};

  List<String> _applied(DjFilters f, _Kind kind) => switch (kind) {
    _Kind.artists => f.artists,
    _Kind.genres => f.genres,
    _Kind.songs => f.trackIds,
  };

  List<String> _selected(_Kind kind) =>
      _pending[kind] ?? _applied(widget.controller.djFilters, kind);

  Map<String, String> _options(_Kind kind) {
    final tracks = widget.controller.tracks;
    Map<String, String> sorted(Iterable<String> values) => {
      for (final v
          in values.where((v) => v.trim().isNotEmpty).toSet().toList()..sort())
        v: v,
    };
    return switch (kind) {
      _Kind.artists => sorted(tracks.map((t) => t.artist)),
      _Kind.genres => sorted(tracks.expand((t) => t.genres)),
      _Kind.songs => {for (final t in tracks) t.id: '${t.title} · ${t.artist}'},
    };
  }

  void _toggle(String value) => setState(() {
    final next = [..._selected(_tab)];
    if (!next.remove(value)) next.add(value);
    _pending[_tab] = next;
  });

  Future<void> _showAll(Map<String, String> options) async {
    final kind = _tab;
    final result = await DjFiltersPanel.choose(
      context,
      '${kind.label} del DJ',
      options,
      _selected(kind),
    );
    if (result != null && mounted) setState(() => _pending[kind] = result);
  }

  Future<void> _apply() async {
    final f = widget.controller.djFilters;
    final next = DjFilters(
      excludedArtists: f.excludedArtists,
      excludedTrackIds: f.excludedTrackIds,
      excludedGenres: f.excludedGenres,
      artists: _selected(_Kind.artists),
      genres: _selected(_Kind.genres),
      trackIds: _selected(_Kind.songs),
    );
    await widget.controller.setDjFilters(next);
    if (mounted) setState(_pending.clear);
  }

  Future<void> _clear() async {
    await widget.controller.setDjFilters(const DjFilters());
    if (mounted) setState(_pending.clear);
  }

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final options = _options(_tab);
    final selected = _selected(_tab);
    final shown = {
      for (final key in selected)
        if (options.containsKey(key)) key,
      ...options.keys.take(_inlineOptions),
    };
    return ModernPanel(
      child: Column(
        key: const ValueKey('dj-filters'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Personalizar',
                  style: Cristal.ui(16, weight: 800, color: pal.text),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _clear,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Text(
                      'Quitar filtros',
                      style: Cristal.ui(11.5, weight: 700, color: pal.text2),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              for (final kind in _Kind.values) ...[
                if (kind.index > 0) const SizedBox(width: 4),
                Expanded(
                  child: ModernToggleChip(
                    label: kind.label,
                    height: 30,
                    centered: true,
                    selected: _tab == kind,
                    onTap: () => setState(() => _tab = kind),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 9),
          if (options.isEmpty)
            Text(
              _tab == _Kind.genres
                  ? 'Tu biblioteca todavía no tiene géneros. Solo usamos los '
                        'metadatos disponibles.'
                  : 'Añade canciones para elegir tus filtros.',
              style: Cristal.ui(12, weight: 500, color: pal.text2),
            )
          else
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final key in shown)
                  ModernToggleChip(
                    label: options[key]!,
                    checkFirst: true,
                    selected: selected.contains(key),
                    onTap: () => _toggle(key),
                  ),
                if (options.length > shown.length)
                  ModernToggleChip(
                    label: 'Ver todos',
                    onTap: () => _showAll(options),
                  ),
              ],
            ),
          const SizedBox(height: 9),
          SizedBox(
            width: double.infinity,
            child: ModernOutlineButton(
              label: 'Aplicar filtros',
              primary: true,
              height: 34,
              fontSize: 13,
              onPressed: _apply,
            ),
          ),
        ],
      ),
    );
  }
}
