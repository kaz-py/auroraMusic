import 'package:flutter/material.dart';
import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/domain/library_collections.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

class ListeningHistoryPage extends StatelessWidget {
  const ListeningHistoryPage({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Historial de reproducción'),
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: 'Recientes'),
            Tab(text: 'Más escuchadas'),
          ],
        ),
      ),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: controller.database.listensRevision,
          builder: (context, revision, _) => TabBarView(
            children: [
              for (final top in [false, true])
                _Listens(
                  key: ValueKey((revision, top)),
                  controller: controller,
                  top: top,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

typedef _Row = ({Track track, int plays, DateTime lastPlayed});

class _Listens extends StatefulWidget {
  const _Listens({super.key, required this.controller, required this.top});
  final AppController controller;
  final bool top;
  @override
  State<_Listens> createState() => _ListensState();
}

class _ListensState extends State<_Listens> {
  final rows = <_Row>[];
  List<_Row> previous = [];
  bool busy = false, failed = false, done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (busy || done) return;
    setState(() {
      busy = true;
      failed = false;
    });
    final c = widget.controller;
    final scope = c.accounts?.profile?.id ?? '';
    try {
      final page = await c.database.readListens(
        scope,
        top: widget.top,
        offset: rows.length,
      );
      final end = page.length < 50;
      if (end && !widget.top && scope.isEmpty) {
        previous = await c.database.readListens(
          scope,
          top: false,
          previous: true,
        );
      }
      if (!mounted || scope != (c.accounts?.profile?.id ?? '')) return;
      rows.addAll(page);
      done = end;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.only(bottom: 24),
    itemCount: 2 + rows.length + (previous.isEmpty ? 0 : previous.length + 1),
    itemBuilder: (context, i) {
      if (i == 0) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Los conteos empiezan con esta versión.'),
        );
      }
      final index = i - 1;
      if (index < rows.length) return _tile(rows[index], index);
      if (index == rows.length) {
        if (done && rows.isNotEmpty) return const SizedBox.shrink();
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: busy
                ? const CircularProgressIndicator()
                : done
                ? const Text('Todavía no hay escuchas registradas')
                : TextButton(
                    onPressed: _load,
                    child: Text(failed ? 'Reintentar' : 'Cargar más'),
                  ),
          ),
        );
      }
      if (index == rows.length + 1) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Recientes anteriores',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        );
      }
      return _tile(previous[index - rows.length - 2], index);
    },
  );

  Widget _tile(_Row row, int index) {
    final track = row.track;
    final unavailable =
        track.id.startsWith(importedFileIdPrefix) && !track.isLocal;
    final format = MaterialLocalizations.of(context);
    final date = row.lastPlayed;
    return ListTile(
      leading: Artwork(track: track, size: 44),
      title: Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (widget.top)
            Wrap(
              spacing: 8,
              children: [
                Text('#${index + 1}'),
                Text(row.plays == 1 ? '1 escucha' : '${row.plays} escuchas'),
              ],
            )
          else
            Text(
              '${format.formatShortDate(date)} ${format.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
            ),
          if (unavailable) const Text('No disponible en este dispositivo'),
        ],
      ),
      onTap: unavailable ? null : () => widget.controller.playTrack(track),
      trailing: unavailable ? null : const Icon(Icons.play_arrow_rounded),
    );
  }
}
