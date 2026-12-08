import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_skin.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Library and search browser used to load tracks into either deck.
class StudioBrowser extends StatefulWidget {
  const StudioBrowser({
    super.key,
    required this.controller,
    required this.library,
    required this.skin,
    required this.searchFocus,
    this.search,
  });

  final StudioController controller;
  final List<Track> Function() library;
  final StudioSkin skin;
  final FocusNode searchFocus;
  final Future<List<Track>> Function(String query)? search;

  @override
  State<StudioBrowser> createState() => _StudioBrowserState();
}

class _StudioBrowserState extends State<StudioBrowser> {
  final _text = TextEditingController();
  List<Track>? _results;
  bool _searching = false;
  String? _searchError;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    final text = query.trim();
    if (text.isEmpty) {
      setState(() {
        _results = null;
        _searchError = null;
      });
      return;
    }
    final search = widget.search;
    if (search == null) {
      setState(() {
        _results = _filter(widget.library(), text);
        _searchError = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final results = await search(text);
      if (!mounted || _text.text.trim() != text) return;
      setState(() => _results = results);
    } catch (exception) {
      if (!mounted || _text.text.trim() != text) return;
      setState(() {
        _results = const [];
        _searchError = exception.toString().replaceFirst(
          RegExp(r'^(Exception|StateError|Bad state):\s*'),
          '',
        );
      });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  static List<Track> _filter(List<Track> tracks, String query) {
    final needle = query.toLowerCase();
    return [
      for (final track in tracks)
        if (track.title.toLowerCase().contains(needle) ||
            track.artist.toLowerCase().contains(needle))
          track,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final skin = widget.skin;
    final query = _text.text.trim();
    final tracks = _results ?? widget.library();
    final visible = query.isEmpty || _results != null
        ? tracks
        : _filter(tracks, query);
    return Container(
      key: const ValueKey('studio-browser'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: skin.panelDecoration(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: widget.searchFocus,
                  style: skin.label(13, color: skin.ink),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Buscar en la biblioteca o en YouTube Music',
                    hintStyle: skin.label(12, color: skin.muted),
                    prefixIcon: Icon(Icons.search, size: 18, color: skin.muted),
                    suffixIcon: _searching
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Buscar',
                            onPressed: () => _runSearch(_text.text),
                            icon: const Icon(Icons.arrow_forward, size: 18),
                          ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: skin.radius,
                      borderSide: BorderSide(color: skin.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: skin.radius,
                      borderSide: BorderSide(
                        color: skin.accent,
                        width: skin.borderWidth,
                      ),
                    ),
                  ),
                  onSubmitted: _runSearch,
                  onChanged: (_) => setState(() {
                    _results = null;
                    _searchError = null;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${visible.length} pista${visible.length == 1 ? '' : 's'}',
                style: skin.label(10),
              ),
            ],
          ),
          if (_searchError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _searchError!,
                style: skin.label(10, color: skin.live),
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      'No hay pistas para cargar.',
                      style: skin.label(12),
                    ),
                  )
                : ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) => _BrowserRow(
                      track: visible[index],
                      skin: skin,
                      onLoadA: () =>
                          widget.controller.load(MixerDeck.a, visible[index]),
                      onLoadB: () =>
                          widget.controller.load(MixerDeck.b, visible[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _BrowserRow extends StatelessWidget {
  const _BrowserRow({
    required this.track,
    required this.skin,
    required this.onLoadA,
    required this.onLoadB,
  });
  final Track track;
  final StudioSkin skin;
  final VoidCallback onLoadA;
  final VoidCallback onLoadB;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox.square(
          dimension: 32,
          child: Artwork(
            track: track,
            artworkContext: ArtworkContext.thumbnailCompact,
            radius: 4,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: skin.label(12, color: skin.ink, weight: FontWeight.w600),
              ),
              Text(
                track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: skin.label(10),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        _LoadButton(label: 'A', skin: skin, onTap: onLoadA),
        const SizedBox(width: 4),
        _LoadButton(label: 'B', skin: skin, onTap: onLoadB),
      ],
    ),
  );
}

class _LoadButton extends StatelessWidget {
  const _LoadButton({
    required this.label,
    required this.skin,
    required this.onTap,
  });
  final String label;
  final StudioSkin skin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: skin.radius,
    child: Container(
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: skin.border),
        borderRadius: skin.radius,
      ),
      child: Text(
        label,
        style: skin.label(11, weight: FontWeight.w800, color: skin.accent),
      ),
    ),
  );
}
