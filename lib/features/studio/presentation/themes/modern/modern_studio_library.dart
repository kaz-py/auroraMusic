/// Load library of the Modern Studio board. Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/application/studio_browse.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

const _sources = {
  StudioSource.all: 'Todo',
  StudioSource.library: 'Biblioteca',
  StudioSource.downloads: 'Descargas',
  StudioSource.playlists: 'Listas',
};

const _durationWidth = 92.0;
const _loadWidth = 66.0;

class ModernStudioLibrary extends StatefulWidget {
  const ModernStudioLibrary({super.key, required this.data});

  final StudioPageData data;

  @override
  State<ModernStudioLibrary> createState() => _ModernStudioLibraryState();
}

class _ModernStudioLibraryState extends State<ModernStudioLibrary> {
  final _text = TextEditingController();
  late final _browse = StudioBrowse(
    library: () => widget.data.library(),
    search: widget.data.search,
    playlists: widget.data.playlists,
  );

  @override
  void dispose() {
    _browse.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _browse,
    builder: (context, _) {
      final c = Cristal.of(context);
      final visible = _browse.visible;
      return KeyedSubtree(
        key: const ValueKey('studio-browser'),
        child: ModernStudioCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _toolbar(c, visible.length),
              if (_browse.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _browse.error!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(12, color: c.like),
                  ),
                ),
              const SizedBox(height: 4),
              _columns(c),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Text(
                          'No hay pistas para cargar.',
                          style: Cristal.ui(13, color: c.text2),
                        ),
                      )
                    : ListView.builder(
                        itemCount: visible.length,
                        itemExtent: MediaQuery.textScalerOf(context).scale(40),
                        itemBuilder: (context, i) => _row(c, visible[i]),
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _toolbar(Cristal c, int shown) => LayoutBuilder(
    builder: (context, box) => Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Biblioteca',
              style: Cristal.ui(18, weight: 800, color: c.text),
            ),
            SizedBox(
              width: box.maxWidth < 300 ? box.maxWidth : 300,
              child: _search(c),
            ),
          ],
        ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final entry in _sources.entries)
              ModernStudioButton(
                label: entry.value,
                height: 30,
                on: _browse.source == entry.key,
                onTap: () => _browse.select(entry.key),
              ),
            const SizedBox(width: 6),
            Text(
              '$shown de ${widget.data.library().length}',
              style: Cristal.ui(12, color: c.text2),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _search(Cristal c) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      controller: _text,
      focusNode: widget.data.searchFocus,
      style: Cristal.ui(13, color: c.text),
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        hintText: 'Buscar para cargar',
        hintStyle: Cristal.ui(13, color: c.text3),
        prefixIcon: IconButton(
          tooltip: 'Buscar',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => _browse.submit(_text.text),
          icon: Icon(Icons.search, size: 16, color: c.text2),
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 32,
        ),
        suffixIcon: _browse.searching
            ? const Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : null,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 32,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        enabledBorder: border(c.border),
        focusedBorder: border(c.accent),
      ),
      onSubmitted: _browse.submit,
      onChanged: _browse.edit,
    );
  }

  Widget _columns(Cristal c) {
    Text head(String text) => Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
      style: Cristal.ui(10, weight: 600, color: c.text3),
    );
    return Row(
      children: [
        const SizedBox(width: 50),
        Expanded(child: head('PISTA')),
        SizedBox(width: _durationWidth, child: head('DURACIÓN')),
        SizedBox(width: _loadWidth, child: head('CARGAR EN')),
      ],
    );
  }

  Widget _row(Cristal c, Track track) => Row(
    children: [
      const SizedBox(width: 8),
      Artwork(
        track: track,
        size: 30,
        radius: 6,
        artworkContext: ArtworkContext.thumbnailCompact,
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cristal.ui(13, weight: 700, color: c.text, height: 1.3),
            ),
            Text(
              track.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cristal.ui(11, color: c.text2, height: 1.3),
            ),
          ],
        ),
      ),
      SizedBox(
        width: _durationWidth,
        child: Text(
          modernStudioTime(track.duration.inSeconds),
          style: Cristal.mono(12, color: c.text2, tracking: 0),
        ),
      ),
      for (final deck in MixerDeck.values)
        Padding(
          padding: const EdgeInsets.only(left: 3),
          child: ModernStudioButton(
            label: deck.name.toUpperCase(),
            tooltip: 'Cargar en deck ${deck.name.toUpperCase()}',
            height: 28,
            minWidth: 30,
            on: widget.data.studio.trackFor(deck)?.id == track.id,
            onTap: () => widget.data.studio.load(deck, track),
          ),
        ),
    ],
  );
}
