import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/features/downloads/presentation/video_downloads_page_data.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';

/// The shared video downloads layout. Themes that do not draw their own
/// page build this.
class VideoDownloadsDefaultLayout extends StatelessWidget {
  const VideoDownloadsDefaultLayout({super.key, required this.data});
  final VideoDownloadsPageData data;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Descargas de video',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Descarga un video público de YouTube como archivo de video.',
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: data.url,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onChanged: data.onUrlChanged,
          onSubmitted: (_) => data.onStart(),
          decoration: InputDecoration(
            labelText: 'Enlace del video de YouTube',
            hintText: 'https://www.youtube.com/watch?v=…',
            errorText: data.validationError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: data.url.text.trim().isEmpty ? null : data.onStart,
            icon: const Icon(Icons.download),
            label: const Text('Descargar video'),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: Text('Carpeta: ${data.folder}')),
            if (data.canOpenFolder)
              IconButton(
                tooltip: 'Abrir carpeta',
                onPressed: data.onOpenFolder,
                icon: const Icon(Icons.folder_open),
              ),
          ],
        ),
        const Divider(height: 24),
        if (data.jobs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Text(
              'Tus videos descargados aparecerán aquí.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
        for (final job in data.jobs)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    job.path == null
                        ? job.url.toString()
                        : p.basename(job.path!),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  if (job.active) ...[
                    LinearProgressIndicator(
                      value: job.progress == 0 ? null : job.progress,
                      minHeight: isBrasa(context) ? 4 : null,
                      color: isBrasa(context)
                          ? Brasa.accent
                          : isModern(context)
                          ? Tracky.mint
                          : null,
                      borderRadius: isBrasa(context)
                          ? BorderRadius.circular(9999)
                          : isModern(context)
                          ? BorderRadius.circular(8)
                          : null,
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => data.onCancel(job),
                        icon: const Icon(Icons.close),
                        label: const Text('Cancelar'),
                      ),
                    ),
                  ] else if (job.error != null)
                    Text(job.error!, style: TextStyle(color: colors.error))
                  else
                    Text(
                      job.path ?? 'Video descargado',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
