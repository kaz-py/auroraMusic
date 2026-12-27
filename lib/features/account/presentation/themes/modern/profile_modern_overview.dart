import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/application/sync_overview.dart';

/// Reads the sync overview on mount and after every sync change.
class ModernSyncOverviewBuilder extends StatefulWidget {
  const ModernSyncOverviewBuilder({
    super.key,
    required this.controller,
    required this.builder,
  });

  final AppController controller;

  /// [overview] is null until the first read finishes.
  final Widget Function(BuildContext context, SyncOverview? overview) builder;

  @override
  State<ModernSyncOverviewBuilder> createState() =>
      _ModernSyncOverviewBuilderState();
}

class _ModernSyncOverviewBuilderState extends State<ModernSyncOverviewBuilder> {
  late Future<SyncOverview> _overview;

  @override
  void initState() {
    super.initState();
    _overview = readSyncOverview(widget.controller);
    widget.controller.sync?.addListener(_reload);
  }

  void _reload() {
    setState(() => _overview = readSyncOverview(widget.controller));
  }

  @override
  void dispose() {
    widget.controller.sync?.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SyncOverview>(
    future: _overview,
    builder: (context, snapshot) => widget.builder(context, snapshot.data),
  );
}

/// Spanish name of a synced data type.
String syncKindName(SyncKind kind) => switch (kind) {
  SyncKind.favorites => 'Favoritos',
  SyncKind.playlists => 'Listas',
  SyncKind.history => 'Historial',
  SyncKind.taste => 'Gustos',
  SyncKind.vetoes => 'Vetos del DJ',
};

IconData syncKindIcon(SyncKind kind) => switch (kind) {
  SyncKind.favorites => Icons.favorite_border_rounded,
  SyncKind.playlists => Icons.library_music_outlined,
  SyncKind.history => Icons.schedule_rounded,
  SyncKind.taste => Icons.auto_awesome_outlined,
  SyncKind.vetoes => Icons.block_rounded,
};

String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// What this device holds of one type, e.g. «9 listas · 248 canciones».
String syncRowDetail(SyncRow row) => switch (row.kind) {
  SyncKind.favorites => _plural(row.count, 'canción', 'canciones'),
  SyncKind.playlists =>
    '${_plural(row.count, 'lista', 'listas')} · '
        '${_plural(row.secondary, 'canción', 'canciones')}',
  SyncKind.history => _plural(
    row.count,
    'canción escuchada',
    'canciones escuchadas',
  ),
  SyncKind.taste =>
    '${_plural(row.count, 'artista', 'artistas')} · '
        '${_plural(row.secondary, 'género', 'géneros')}',
  SyncKind.vetoes =>
    '${_plural(row.count, 'artista', 'artistas')} · '
        '${_plural(row.secondary, 'canción', 'canciones')}',
};
