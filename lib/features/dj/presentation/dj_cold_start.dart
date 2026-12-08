import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';

/// Cold start: no likes or history yet. Asks for 3-5 favorite artists and
/// seeds the local profile with them instead of an alphabetical fallback.
class DjColdStartCard extends StatefulWidget {
  const DjColdStartCard({super.key, required this.controller});
  final AppController controller;

  static const minArtists = 3;
  static const maxArtists = 5;

  @override
  State<DjColdStartCard> createState() => _DjColdStartCardState();
}

class _DjColdStartCardState extends State<DjColdStartCard> {
  late final List<String> _artists;
  late final Set<String> _selected;
  String _query = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _artists =
        widget.controller.tracks
            .map((track) => track.artist.trim())
            .where((artist) => artist.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    _selected = {...widget.controller.djSeedArtists};
  }

  List<String> get _visible {
    final query = _query.trim().toLowerCase();
    final matches = query.isEmpty
        ? _artists
        : [
            for (final artist in _artists)
              if (artist.toLowerCase().contains(query)) artist,
          ];
    return matches.take(24).toList();
  }

  void _toggle(String artist) {
    setState(() {
      if (_selected.contains(artist)) {
        _selected.remove(artist);
      } else if (_selected.length < DjColdStartCard.maxArtists) {
        _selected.add(artist);
      }
    });
  }

  Future<void> _apply() async {
    setState(() => _saving = true);
    await widget.controller.setDjSeedArtists(_selected.toList());
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final complete =
        _selected.length >= DjColdStartCard.minArtists &&
        _selected.length <= DjColdStartCard.maxArtists;
    return Card(
      key: const ValueKey('dj-cold-start'),
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Elige 3 a 5 artistas que te gusten',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Con eso empezamos tu perfil. Puedes cambiarlo cuando quieras.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('dj-cold-start-search'),
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Busca un artista',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            if (_artists.isEmpty)
              const Text(
                'Añade canciones a tu biblioteca para elegir artistas.',
              )
            else if (_visible.isEmpty)
              const Text('No hay artistas que coincidan con la búsqueda.')
            else
              SizedBox(
                height: 168,
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final artist in _visible)
                        FilterChip(
                          label: Text(artist),
                          selected: _selected.contains(artist),
                          onSelected: (_) => _toggle(artist),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('dj-cold-start-apply'),
                  onPressed: complete && !_saving ? _apply : null,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: const Text('Empezar con estos artistas'),
                ),
                Text(
                  '${_selected.length} de 3 a 5',
                  style: TextStyle(
                    color: complete
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
