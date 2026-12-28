import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/presentation/dj_cold_start.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Most artist chips on screen at once; the search narrows the rest.
const _maxChips = 24;

/// Cold start card: pick 3 to 5 artists to seed the profile.
class ModernDjColdStart extends StatefulWidget {
  const ModernDjColdStart({
    super.key,
    required this.controller,
    required this.onSkip,
    required this.onApplied,
    this.minHeight = 0,
  });

  final AppController controller;
  final VoidCallback onSkip, onApplied;
  final double minHeight;

  @override
  State<ModernDjColdStart> createState() => _ModernDjColdStartState();
}

class _ModernDjColdStartState extends State<ModernDjColdStart> {
  late final Set<String> _selected = {...widget.controller.djSeedArtists};
  String _query = '';
  bool _saving = false;

  /// One track per artist, used as the chip picture.
  Map<String, Track> get _artists {
    final byArtist = <String, Track>{};
    for (final track in widget.controller.tracks) {
      final artist = track.artist.trim();
      if (artist.isNotEmpty) byArtist.putIfAbsent(artist, () => track);
    }
    return byArtist;
  }

  void _toggle(String artist) => setState(() {
    if (!_selected.remove(artist) &&
        _selected.length < DjColdStartCard.maxArtists) {
      _selected.add(artist);
    }
  });

  Future<void> _apply() async {
    setState(() => _saving = true);
    await widget.controller.setDjSeedArtists(_selected.toList());
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onApplied();
  }

  /// How many more artists may still be added, once there are enough.
  String _more(bool complete) {
    final left = DjColdStartCard.maxArtists - _selected.length;
    if (!complete || left <= 0) return '';
    return left == 1 ? ' · podés sumar uno más' : ' · podés sumar $left más';
  }

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final artists = _artists;
    final query = _query.trim().toLowerCase();
    final visible =
        (artists.keys.where((a) => a.toLowerCase().contains(query)).toList()
              ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())))
            .take(_maxChips);
    final complete = _selected.length >= DjColdStartCard.minArtists;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide(color: color),
    );
    return ModernPanel(
      radius: 28,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (widget.minHeight - 42).clamp(0.0, double.infinity),
        ),
        child: Column(
          key: const ValueKey('dj-cold-start'),
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ModernPill('Arranque en frío', color: pal.accent),
            const SizedBox(height: 10),
            Text(
              'Elige 3 a 5 artistas que te gusten',
              textAlign: TextAlign.center,
              style: Cristal.ui(
                30,
                weight: 800,
                color: pal.text,
                tracking: -.03,
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Text(
                'Con eso alcanza para la primera tanda. Después el DJ aprende de '
                'lo que saltes, de lo que repitas y de lo que vetes.',
                textAlign: TextAlign.center,
                style: Cristal.ui(13, weight: 500, color: pal.text2),
              ),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: TextField(
                key: const ValueKey('dj-cold-start-search'),
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  filled: false,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  hintText: 'Buscá un artista',
                  isDense: true,
                  enabledBorder: border(pal.border),
                  focusedBorder: border(pal.accent),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (artists.isEmpty)
              const Text(
                'Añade canciones a tu biblioteca para elegir artistas.',
                textAlign: TextAlign.center,
              )
            else if (visible.isEmpty)
              const Text(
                'No hay artistas que coincidan con la búsqueda.',
                textAlign: TextAlign.center,
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final artist in visible)
                      ModernToggleChip(
                        height: 44,
                        label: artist,
                        selected: _selected.contains(artist),
                        leading: Artwork(
                          track: artists[artist]!,
                          size: 30,
                          radius: 15,
                        ),
                        onTap: () => _toggle(artist),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 8,
              children: [
                Text.rich(
                  TextSpan(
                    text:
                        '${_selected.length} de '
                        '${DjColdStartCard.minArtists} a '
                        '${DjColdStartCard.maxArtists}',
                    children: [
                      TextSpan(
                        text: _more(complete),
                        style: Cristal.ui(12.5, weight: 500, color: pal.text2),
                      ),
                    ],
                  ),
                  style: Cristal.ui(12.5, weight: 700, color: pal.text),
                ),
                ModernOutlineButton(
                  key: const ValueKey('dj-cold-start-apply'),
                  label: 'Empezar con estos',
                  primary: true,
                  radius: 22,
                  onPressed: complete && !_saving ? _apply : null,
                ),
                TextButton(
                  onPressed: widget.onSkip,
                  child: Text(
                    'Saltar por ahora',
                    style: Cristal.ui(13, weight: 700, color: pal.text2),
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
