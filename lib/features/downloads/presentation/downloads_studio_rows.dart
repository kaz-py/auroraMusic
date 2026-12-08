/// Download cards, rows and table for the local downloads console.
library;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_studio_style.dart';
import 'package:aurora_music/shared/widgets/studio_symbols.dart';

/// Slush: shadowless row; status in a pill and a 6 px mint progress bar over
/// `inset`.
class DownloadJobCard extends StatelessWidget {
  const DownloadJobCard({
    super.key,
    required this.controller,
    required this.job,
  });

  final AppController controller;
  final DownloadJob job;

  @override
  Widget build(BuildContext context) =>
      isSlush(context) ? _slushRow(context) : _card(context);

  Widget _slushRow(BuildContext context) {
    final p = context.slush;
    return Padding(
      padding: const EdgeInsets.only(bottom: SlushSpacing.s12),
      child: downloadPanel(
        context,
        nested: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Artwork(
                  track: job.track,
                  artworkContext: ArtworkContext.thumbnailDetail,
                  radius: SlushRadius.r12,
                ),
                const SizedBox(width: SlushSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                      Text(
                        '${job.track.artist}${job.track.album == null ? '' : ' · ${job.track.album}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                          color: p.ink2,
                        ),
                      ),
                      Text(
                        downloadFormat(job),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .5,
                          color: p.ink3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: SlushSpacing.s8),
            SlushPill(
              downloadStatus(job),
              color: downloadStatusColor(job.status),
            ),
            if (job.status == DownloadStatus.downloading) ...[
              const SizedBox(height: SlushSpacing.s8),
              ClipRRect(
                borderRadius: BorderRadius.circular(SlushRadius.pill),
                child: LinearProgressIndicator(
                  value: job.progress.clamp(0, 1),
                  minHeight: 6,
                  color: Slush.mint,
                  backgroundColor: p.inset,
                ),
              ),
            ],
            if (job.localPath != null) ...[
              const SizedBox(height: SlushSpacing.s8),
              SelectableText(
                'Destino: ${job.localPath}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: p.ink3,
                ),
              ),
            ],
            if (job.error != null) ...[
              const SizedBox(height: SlushSpacing.s8),
              Text(
                job.error!,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.error,
                ),
              ),
            ],
            const SizedBox(height: SlushSpacing.s4),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: SlushSpacing.s4,
                children: _actions(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: downloadPanel(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Artwork(
                track: job.track,
                artworkContext: ArtworkContext.thumbnailDetail,
                radius: 4,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      downloadFormat(job),
                      style: downloadStamp(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    Text(
                      job.track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Newsreader',
                        fontSize: 24,
                      ),
                    ),
                    Text(
                      '${job.track.artist}${job.track.album == null ? '' : ' · ${job.track.album}'}',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          downloadWell(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(downloadStatus(job), style: downloadStamp()),
                if (job.status == DownloadStatus.downloading) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: job.progress.clamp(0, 1),
                    minHeight: isBrasa(context) ? 4 : null,
                    borderRadius: isBrasa(context)
                        ? BorderRadius.circular(9999)
                        : isModern(context)
                        ? BorderRadius.circular(8)
                        : null,
                    color: isBrasa(context)
                        ? Brasa.accent
                        : isModern(context)
                        ? Tracky.mint
                        : Theme.of(context).colorScheme.primaryContainer,
                  ),
                ],
                if (job.localPath != null) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    'Destino: ${job.localPath}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ],
                if (job.error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    job.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: _actions(context)),
        ],
      ),
    ),
  );

  List<Widget> _actions(BuildContext context) => [
    if (job.status == DownloadStatus.completed)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Reproducir ${job.track.title}',
        onPressed: () =>
            controller.playTrack(job.track.copyWith(localPath: job.localPath)),
        icon: const Icon(StudioSymbols.playArrow),
      ),
    if (job.status == DownloadStatus.downloading ||
        job.status == DownloadStatus.queued)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Cancelar descarga',
        onPressed: () => controller.cancelDownload(job),
        icon: const Icon(Icons.close),
      ),
    if (job.status == DownloadStatus.failed ||
        job.status == DownloadStatus.cancelled)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Reintentar descarga',
        onPressed: () => controller.retryDownload(job),
        icon: const Icon(StudioSymbols.restartAlt),
      ),
    if (job.status == DownloadStatus.completed)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Eliminar archivo descargado',
        onPressed: () => _delete(context),
        icon: const Icon(StudioSymbols.deleteOutline),
      ),
  ];

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Eliminar descarga'),
        content: Text(
          'Se eliminará el archivo descargado de «${job.track.title}». Tus favoritos y listas se conservarán. Si está reproduciéndose, se detendrá.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar archivo'),
          ),
        ],
      ),
    );
    if (confirmed == true) await controller.removeDownload(job);
  }
}

/// Wide table of downloads with per-file size.
class DownloadsTable extends StatelessWidget {
  const DownloadsTable({
    super.key,
    required this.controller,
    required this.jobs,
    required this.sizes,
  });

  final AppController controller;
  final List<DownloadJob> jobs;
  final Map<String, int> sizes;

  String _size(DownloadJob job) =>
      downloadSizeLabel(sizes[job.localPath ?? job.track.localPath]);

  @override
  Widget build(BuildContext context) => downloadWell(
    context,
    child: Column(
      children: [
        _tableRow(context, const [
          Text('#'),
          Text('PORTADA'),
          Text('TÍTULO DE LA PISTA'),
          Text('ARTISTA'),
          Text('ÁLBUM'),
          Text('FORMATO'),
          Text('TAMAÑO'),
          Text('SUBCARPETA LOCAL'),
          Text('ACCIONES'),
        ], header: true),
        for (final (index, job) in jobs.indexed)
          _tableRow(context, [
            Text((index + 1).toString().padLeft(2, '0')),
            Artwork(
              track: job.track,
              artworkContext: ArtworkContext.thumbnailCompact,
              radius: 4,
            ),
            Text(
              job.track.title,
              style: isSlush(context)
                  ? TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: context.slush.ink,
                    )
                  : const TextStyle(fontFamily: 'Newsreader', fontSize: 18),
            ),
            Text(job.track.artist),
            Text(job.track.album ?? 'No disponible'),
            Text(downloadFormat(job)),
            Text(_size(job)),
            Text(
              job.localPath == null
                  ? 'No disponible'
                  : p.dirname(job.localPath!),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            Wrap(children: _actions(context, job)),
          ]),
      ],
    ),
  );

  Widget _tableRow(
    BuildContext context,
    List<Widget> values, {
    bool header = false,
  }) => Container(
    decoration: BoxDecoration(
      color: header
          ? (isSlush(context)
                ? context.slush.inset
                : Theme.of(context).colorScheme.surfaceContainer)
          : null,
      border: isSlush(context) && !header
          ? Border(
              bottom: BorderSide(
                color: context.slush.divider,
                width: SlushStroke.divider,
              ),
            )
          : null,
    ),
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            flex: [1, 2, 5, 3, 3, 2, 2, 4, 3][i],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: header ? (isSlush(context) ? 12 : 10) : 13,
                  color: header
                      ? (isSlush(context)
                            ? context.slush.ink2
                            : Theme.of(context).colorScheme.onSurfaceVariant)
                      : null,
                ),
                child: values[i],
              ),
            ),
          ),
      ],
    ),
  );

  List<Widget> _actions(BuildContext context, DownloadJob job) => [
    if (job.status == DownloadStatus.completed)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Reproducir ${job.track.title}',
        onPressed: () =>
            controller.playTrack(job.track.copyWith(localPath: job.localPath)),
        icon: const Icon(StudioSymbols.playArrow),
      ),
    if (job.status == DownloadStatus.downloading ||
        job.status == DownloadStatus.queued)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Cancelar descarga',
        onPressed: () => controller.cancelDownload(job),
        icon: const Icon(Icons.close),
      ),
    if (job.status == DownloadStatus.failed ||
        job.status == DownloadStatus.cancelled)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Reintentar descarga',
        onPressed: () => controller.retryDownload(job),
        icon: const Icon(StudioSymbols.restartAlt),
      ),
    if (job.status == DownloadStatus.completed)
      IconButton(
        style: downloadIconStyle(context),
        tooltip: 'Eliminar archivo descargado',
        onPressed: () => _delete(context, job),
        icon: const Icon(StudioSymbols.deleteOutline),
      ),
  ];

  Future<void> _delete(BuildContext context, DownloadJob job) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Eliminar descarga'),
        content: Text(
          'Se eliminará el archivo descargado de «${job.track.title}». Tus favoritos y listas se conservarán. Si está reproduciéndose, se detendrá.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar archivo'),
          ),
        ],
      ),
    );
    if (confirmed == true) await controller.removeDownload(job);
  }
}
