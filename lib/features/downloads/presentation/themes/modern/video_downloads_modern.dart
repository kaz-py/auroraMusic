import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/features/downloads/application/video_downloads_controller.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_files.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_format.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_panel.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_scaffold.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_theme.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';

/// Modern layout of the video downloads page: the "Descargar vídeos" tab.
class ModernVideoDownloadsTheme extends VideoDownloadsTheme {
  const ModernVideoDownloadsTheme();

  @override
  Widget buildPage(BuildContext context, VideoDownloadsPageData data) =>
      _ModernVideoDownloads(data: data);
}

class _ModernVideoDownloads extends StatelessWidget {
  const _ModernVideoDownloads({required this.data});

  final VideoDownloadsPageData data;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([data.app]),
    builder: (context, _) => ModernDownloadsScaffold(
      videoTab: true,
      onSection: data.onSection,
      files: _files(context),
      panel: (hide) => ModernDownloadsPanel(
        link: ModernVideoLink(
          url: data.url,
          error: data.validationError,
          onChanged: data.onUrlChanged,
          onStart: data.onStart,
        ),
        videos: data.jobs,
        app: data.app,
        onCancelVideo: data.onCancel,
        onHide: hide,
      ),
    ),
  );

  Widget _files(BuildContext context) {
    final done = [
      for (final job in data.jobs)
        if (!job.active && job.error == null) job,
    ];
    const gap = SizedBox(height: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ModernFolderBar(
          path: modernFolderLabel(data.folder),
          summary: done.length == 1
              ? '1 vídeo descargado en esta sesión'
              : '${done.length} vídeos descargados en esta sesión',
          onOpen: data.canOpenFolder ? data.onOpenFolder : null,
        ),
        gap,
        const ModernFilesHeader(album: false),
        if (done.isEmpty) ...[
          gap,
          const ModernFilesNote('Tus vídeos descargados aparecerán aquí.'),
        ],
        for (final job in done) ...[gap, _row(context, job)],
      ],
    );
  }

  Widget _row(BuildContext context, VideoDownloadJob job) {
    final c = Cristal.of(context);
    return ModernFileRow(
      key: ValueKey(job.id),
      cover: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.border),
        ),
        child: Icon(Icons.videocam_outlined, size: 20, color: c.text2),
      ),
      title: job.path == null ? job.url.toString() : p.basename(job.path!),
      hasAlbum: false,
      format: modernFileFormat(job.path),
      size: modernSizeLabel(job.bytes),
    );
  }
}
