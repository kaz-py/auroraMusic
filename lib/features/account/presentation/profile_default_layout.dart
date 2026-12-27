import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/presentation/account_avatar.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_stats.dart';
import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';

/// Default (shared) layout of the profile page: header plus FMTracker stats.
/// Themes call it until they get their own design.
class ProfileDefaultLayout extends StatelessWidget {
  const ProfileDefaultLayout({super.key, required this.data});

  final ProfilePageData data;

  @override
  Widget build(BuildContext context) {
    final c = data.controller;
    final lb = data.fmtracker;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(controller: c, username: lb?.username),
        ListTile(
          leading: const Icon(Icons.history),
          title: const Text('Historial de reproducción'),
          trailing: const Icon(Icons.chevron_right),
          onTap: data.onHistory,
        ),
        const SizedBox(height: 20),
        if (lb == null)
          const _Empty(text: 'FMTracker no está disponible en esta versión.')
        else
          ListenableBuilder(
            listenable: lb,
            builder: (context, _) {
              final future = data.statsFuture();
              if (future == null) {
                return _Empty(
                  text:
                      'Conecta FMTracker en Ajustes para ver tus estadísticas.',
                );
              }
              return _Stats(
                range: data.range,
                future: future,
                onRange: data.onRange,
                onRefresh: data.onRefresh,
              );
            },
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller, this.username});
  final AppController controller;
  final String? username;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final name = controller.profileName;
    final avatar = controller.profileAvatar;
    return Row(
      children: [
        AccountAvatar(bytes: avatar, radius: 36),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isEmpty ? 'Tu perfil' : name,
                style: t.headlineMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (username != null)
                Text('FMTracker · $username', style: t.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => StudioPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(text, style: Theme.of(context).textTheme.bodyLarge)],
    ),
  );
}

class _Stats extends StatelessWidget {
  const _Stats({
    required this.range,
    required this.future,
    required this.onRange,
    required this.onRefresh,
  });
  final StatsRange range;
  final Future<ListenStats> future;
  final ValueChanged<StatsRange> onRange;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<StatsRange>(
                  key: const ValueKey('profile-range'),
                  showSelectedIcon: false,
                  segments: [
                    for (final r in StatsRange.values)
                      ButtonSegment(value: r, label: Text(r.label)),
                  ],
                  selected: {range},
                  onSelectionChanged: (s) => onRange(s.first),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Actualizar',
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FutureBuilder<ListenStats>(
          future: future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              return const _Empty(
                text:
                    'No se pudieron cargar las estadísticas. Inténtalo de nuevo más tarde.',
              );
            }
            return StatsView(stats: snap.data!);
          },
        ),
      ],
    );
  }
}

/// Contenido de las estadísticas (público para pruebas).
class StatsView extends StatelessWidget {
  const StatsView({super.key, required this.stats});
  final ListenStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    if (s.recordings.isEmpty && s.artists.isEmpty && s.totalListens == 0) {
      return const _Empty(text: 'Aún no hay escuchas en este rango.');
    }
    final tiles = [
      _Tile('Scrobbles', '${s.totalListens}', 'en toda tu cuenta'),
      _Tile(
        'Canción más escuchada',
        s.topTrack?.name ?? 'Sin datos',
        s.topTrack == null
            ? null
            : '${s.topTrack!.subtitle ?? ''} · ${s.topTrack!.count} escuchas',
      ),
      _Tile(
        'Artista más escuchado',
        s.topArtist?.name ?? 'Sin datos',
        s.topArtist == null ? null : '${s.topArtist!.count} escuchas',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final t in tiles) SizedBox(width: 260, child: t)],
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
    final t = Theme.of(context).textTheme;
    return StudioPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.labelMedium),
          const SizedBox(height: 6),
          Text(
            value,
            style: t.titleLarge,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (detail != null)
            Text(
              detail!,
              style: t.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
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
    final t = Theme.of(context).textTheme;
    return StudioPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.titleMedium),
          const SizedBox(height: 8),
          for (final (i, item) in items.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text('${i + 1}')),
                  Expanded(
                    child: Text(
                      item.subtitle == null
                          ? item.name
                          : '${item.name} — ${item.subtitle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (item.count > 0)
                    Text('${item.count}', style: t.labelMedium),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
