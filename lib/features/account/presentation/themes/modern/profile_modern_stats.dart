import 'package:flutter/material.dart';

import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_stats.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

const _tileWidth = 260.0;

/// FMTracker listening stats under the account block, with outlined surfaces.
class ModernProfileStats extends StatelessWidget {
  const ModernProfileStats({super.key, required this.data});

  final ProfilePageData data;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final fmtracker = data.fmtracker;
    final username = fmtracker?.username;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Estadísticas de escucha',
          style: Cristal.ui(19, weight: 800, color: c.text),
        ),
        if (username != null)
          Text(
            'FMTracker · $username',
            style: Cristal.ui(13, weight: 500, color: c.text2),
          ),
        const SizedBox(height: 12),
        if (fmtracker == null)
          const _Notice('FMTracker no está disponible en esta versión.')
        else
          ListenableBuilder(
            listenable: fmtracker,
            builder: (context, _) {
              final future = data.statsFuture();
              if (future == null) {
                return _Notice(
                  'Conecta FMTracker en Ajustes para ver '
                  'tus estadísticas.',
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Ranges(data: data),
                  const SizedBox(height: 12),
                  FutureBuilder<ListenStats>(
                    future: future,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError) {
                        return const _Notice(
                          'No se pudieron cargar las estadísticas. Inténtalo '
                          'de nuevo más tarde.',
                        );
                      }
                      return _Stats(snapshot.data!);
                    },
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _Ranges extends StatelessWidget {
  const _Ranges({required this.data});

  final ProfilePageData data;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: ModernSegmented(
          key: const ValueKey('profile-range'),
          labels: [for (final range in StatsRange.values) range.label],
          selected: StatsRange.values.indexOf(data.range),
          onSelect: (i) => data.onRange(StatsRange.values[i]),
        ),
      ),
      const SizedBox(width: 8),
      ModernIconButton(
        icon: Icons.refresh_rounded,
        tooltip: 'Actualizar',
        onPressed: data.onRefresh,
      ),
    ],
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ModernPanel(
    padding: const EdgeInsets.all(16),
    child: Text(
      text,
      style: Cristal.ui(14, weight: 500, color: Cristal.of(context).text2),
    ),
  );
}

class _Stats extends StatelessWidget {
  const _Stats(this.stats);

  final ListenStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    if (s.recordings.isEmpty && s.artists.isEmpty && s.totalListens == 0) {
      return const _Notice('Aún no hay escuchas en este rango.');
    }
    final top = s.topTrack;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Tile('Scrobbles', '${s.totalListens}', 'en toda tu cuenta'),
            _Tile(
              'Canción más escuchada',
              top?.name ?? 'Sin datos',
              top == null
                  ? null
                  : '${top.subtitle ?? ''} · ${top.count} escuchas',
            ),
            _Tile(
              'Artista más escuchado',
              s.topArtist?.name ?? 'Sin datos',
              s.topArtist == null ? null : '${s.topArtist!.count} escuchas',
            ),
          ],
        ),
        if (s.recordings.isNotEmpty) ...[
          const SizedBox(height: 20),
          _TopList('Top canciones', s.recordings),
        ],
        if (s.artists.isNotEmpty) ...[
          const SizedBox(height: 12),
          _TopList('Top artistas', s.artists),
        ],
        if (s.recent.isNotEmpty) ...[
          const SizedBox(height: 12),
          _TopList('Escuchadas hace poco', [
            for (final r in s.recent) StatItem(r.title, 0, subtitle: r.artist),
          ]),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, this.detail);

  final String label, value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return SizedBox(
      width: _tileWidth,
      child: ModernPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Cristal.ui(12, weight: 600, color: c.text2)),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Cristal.ui(18, weight: 800, color: c.text),
            ),
            if (detail != null)
              Text(
                detail!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(12, weight: 500, color: c.text2),
              ),
          ],
        ),
      ),
    );
  }
}

class _TopList extends StatelessWidget {
  const _TopList(this.title, this.items);

  final String title;
  final List<StatItem> items;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final style = Cristal.ui(13.5, weight: 500, color: c.text);
    return ModernPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Cristal.ui(15, weight: 700, color: c.text)),
          const SizedBox(height: 8),
          for (final (i, item) in items.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text('${i + 1}', style: style)),
                  Expanded(
                    child: Text(
                      item.subtitle == null
                          ? item.name
                          : '${item.name} — ${item.subtitle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                  if (item.count > 0)
                    Text(
                      '${item.count}',
                      style: Cristal.mono(12, color: c.text2),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
