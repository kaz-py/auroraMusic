import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_add_rows.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';

/// Widest add sheet on desktop.
const _addSheetWidth = 640.0;

/// Distance from the end of the results at which the next page loads.
const _loadMoreExtent = 600.0;

/// Opens «Añadir a la Jam» with the Modern shape.
Future<void> showModernJamAdd(BuildContext context, JamController jam) =>
    showModernJamSheet(
      context,
      (_) => ModernJamAddSheet(jam: jam),
      maxWidth: _addSheetWidth,
      tall: true,
    );

/// «Añadir a la Jam»: recommended for the group, search, playlists and
/// favorites, as outlined tabs with the thin-row lists of the board.
class ModernJamAddSheet extends StatefulWidget {
  const ModernJamAddSheet({super.key, required this.jam});
  final JamController jam;

  @override
  State<ModernJamAddSheet> createState() => _ModernJamAddSheetState();
}

class _ModernJamAddSheetState extends State<ModernJamAddSheet> {
  static const _tabs = [
    'Recomendado',
    'Buscar',
    'Mis playlists',
    'Favoritos y recientes',
  ];
  final _query = TextEditingController();
  int _tab = 0;
  JamController get jam => widget.jam;

  @override
  void initState() {
    super.initState();
    jam.refreshSuggestions();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _say(String text) =>
      showUndoSnackBar(ScaffoldMessenger.maybeOf(context), Text(text));

  void _addOne(Track t) {
    final ok = jam.addTracks([t]);
    _say(
      ok ? '«${t.title}» añadida a la Jam.' : jam.error ?? 'No se pudo añadir.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return AnimatedBuilder(
      animation: jam,
      builder: (context, _) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Añadir a la Jam',
                    style: Cristal.ui(22, weight: 800, color: pal.text),
                  ),
                ),
                ModernJamRowButton(
                  icon: Icons.close,
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          if (!jam.canAdd)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: ModernJamNotice(
                jam.error ??
                    'Ahora mismo no puedes añadir canciones a esta Jam.',
                icon: Icons.lock_outline,
              ),
            ),
          _progress(context),
          Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  for (final (i, label) in _tabs.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    ModernChip(
                      label: label,
                      selected: _tab == i,
                      onTap: () => setState(() => _tab = i),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              0 => _recommended(context),
              1 => _search(context),
              2 => _playlists(context),
              _ => _library(context),
            },
          ),
        ],
      ),
    );
  }

  Widget _progress(BuildContext context) =>
      ValueListenableBuilder<JamAddProgress>(
        valueListenable: jam.addProgress,
        builder: (context, p, _) {
          if (!p.running && p.message == null) return const SizedBox.shrink();
          final pal = Cristal.of(context);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (p.running) ...[
                  LinearProgressIndicator(
                    minHeight: 2,
                    value: p.total > 0 ? p.done / p.total : null,
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.running
                            ? 'Añadiendo ${p.done} de ${p.total}… (por lotes, '
                                  'para no saturar la Jam)'
                            : p.message!,
                        style: Cristal.ui(12, weight: 500, color: pal.text2),
                      ),
                    ),
                    if (p.running)
                      ModernChip(label: 'Cancelar', onTap: jam.cancelAdd),
                  ],
                ),
              ],
            ),
          );
        },
      );

  EdgeInsets get _listPadding => const EdgeInsets.fromLTRB(20, 0, 20, 20);

  Widget _recommended(BuildContext context) {
    final items = jam.groupSuggestions;
    if (items.isEmpty) {
      return ModernJamEmpty(
        text:
            'Aún no hay recomendaciones. Cuando haya más gente, Aurora mezcla '
            'lo que le gusta a cada quien.',
        icon: Icons.auto_awesome,
        action: ModernOutlineButton(
          label: 'Buscar recomendaciones',
          icon: Icons.refresh,
          height: 40,
          onPressed: jam.refreshSuggestions,
        ),
      );
    }
    return ListView(
      padding: _listPadding,
      children: [
        for (final s in items)
          ModernJamTrackRow(
            track: jamTrackAsTrack(s.track),
            subtitle: '${s.track.artist} · ${s.reason}',
            tooltip: 'Añadir ${s.track.title} a la cola',
            lead: JamAvatar(
              name: s.forName,
              size: 18,
              image: jam.avatarOf(s.forId),
            ),
            onAdd: jam.canAdd ? () => jam.addSuggestion(s) : null,
          ),
      ],
    );
  }

  Widget _trackRow(Track t) => ModernJamTrackRow(
    track: t,
    subtitle: t.artist,
    tooltip: 'Añadir ${t.title} a la Jam',
    onAdd: jam.canAdd ? () => _addOne(t) : null,
  );

  Widget _search(BuildContext context) {
    final pal = Cristal.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(23),
      borderSide: BorderSide(color: pal.border),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: jam.search,
            style: Cristal.ui(14, weight: 500, color: pal.text),
            decoration: InputDecoration(
              hintText: 'Título, artista o álbum',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 14,
              ),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: BorderSide(color: pal.accent),
              ),
              suffixIcon: IconButton(
                tooltip: 'Buscar',
                onPressed: jam.searching ? null : () => jam.search(_query.text),
                icon: const Icon(Icons.search),
              ),
            ),
          ),
        ),
        if (jam.searching) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: jam.results.isEmpty
              ? ModernJamEmpty(
                  text: jam.searching
                      ? 'Buscando…'
                      : _query.text.trim().isEmpty
                      ? 'Escribe lo que quieras escuchar y pulsa Intro.'
                      : 'No encontramos canciones para esa búsqueda.',
                  icon: Icons.search,
                )
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.extentAfter < _loadMoreExtent &&
                        jam.hasMoreResults) {
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => jam.loadMoreResults(),
                      );
                    }
                    return false;
                  },
                  child: ListView.builder(
                    padding: _listPadding,
                    itemCount: jam.results.length + (jam.loadingMore ? 1 : 0),
                    itemBuilder: (_, i) => i < jam.results.length
                        ? _trackRow(jam.results[i])
                        : const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(
                              child: SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _playlists(BuildContext context) {
    final lists = jam.app.playlists;
    if (lists.isEmpty) {
      return const ModernJamEmpty(
        text:
            'Aún no tienes playlists. Crea una desde tu biblioteca y podrás '
            'meterla entera en la Jam.',
        icon: Icons.library_music_outlined,
      );
    }
    final byId = {for (final t in jam.app.tracks) t.id: t};
    return ListView(
      padding: _listPadding,
      children: [
        for (final p in lists)
          ModernJamPlaylistRow(
            key: ValueKey(p.id),
            playlist: p,
            tracks: [
              for (final id in p.trackIds)
                if (byId[id] != null) byId[id]!,
            ],
            canAdd: jam.canAdd,
            running: jam.addProgress.value.running,
            isHost: jam.isHost,
            onAdd: (mode, label) {
              jam.addPlaylist(p, mode: mode);
              _say('$label: «${p.name}»');
            },
          ),
      ],
    );
  }

  Widget _library(BuildContext context) {
    final pal = Cristal.of(context);
    final byId = {for (final t in jam.app.tracks) t.id: t};
    final favorites = [
      for (final id in jam.app.favoriteIds)
        if (byId[id] != null) byId[id]!,
    ];
    final recents = jam.app.recentTracks.take(_listLimit).toList();
    if (favorites.isEmpty && recents.isEmpty) {
      return const ModernJamEmpty(
        text:
            'Todavía no hay favoritos ni reproducciones recientes. Escucha '
            'algo y volverá aquí.',
        icon: Icons.history,
      );
    }
    Widget head(String t) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text(t, style: Cristal.ui(15, weight: 800, color: pal.text)),
    );
    return ListView(
      padding: _listPadding,
      children: [
        if (favorites.isNotEmpty) ...[
          head('Favoritos'),
          for (final t in favorites.take(_listLimit)) _trackRow(t),
        ],
        if (recents.isNotEmpty) ...[
          head('Recientes'),
          for (final t in recents) _trackRow(t),
        ],
      ],
    );
  }
}

/// Most favorites and recents listed per section.
const _listLimit = 30;
