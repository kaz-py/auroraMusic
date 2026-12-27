import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/downloads/application/video_downloads_controller.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Link field of the panel; the page that hosts it owns the text.
class ModernVideoLink {
  const ModernVideoLink({
    required this.url,
    required this.error,
    required this.onChanged,
    required this.onStart,
  });

  final TextEditingController url;
  final String? error;
  final ValueChanged<String> onChanged;
  final VoidCallback onStart;
}

/// Side panel "En curso": the video link and every unfinished download.
class ModernDownloadsPanel extends StatelessWidget {
  const ModernDownloadsPanel({
    super.key,
    required this.link,
    required this.videos,
    required this.app,
    required this.onCancelVideo,
    this.onHide,
  });

  final ModernVideoLink link;
  final List<VideoDownloadJob> videos;

  /// Audio downloads; null when the page runs without the library.
  final AppController? app;
  final ValueChanged<VideoDownloadJob> onCancelVideo;
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final jobs = [
      for (final job in videos)
        if (job.active || job.error != null)
          _Job(
            icon: Icons.videocam_outlined,
            title: job.url.toString(),
            progress: job.active ? job.progress : null,
            detail: job.error ?? '${_percent(job.progress)} %, vídeo',
            failed: job.error != null,
            actionLabel: 'Cancelar descarga de ${job.url}',
            onAction: job.active ? () => onCancelVideo(job) : null,
          ),
      for (final job in app?.downloads ?? const <DownloadJob>[])
        if (job.status != DownloadStatus.completed) _audioJob(job),
    ];
    return ModernPanel(
      radius: 28,
      padding: const EdgeInsets.all(21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'En curso',
                    style: Cristal.ui(18, weight: 800, color: c.text),
                  ),
                ),
              ),
              if (onHide != null)
                ModernIconButton(
                  icon: Icons.view_sidebar_outlined,
                  tooltip: 'Ocultar panel',
                  size: 20,
                  onPressed: onHide,
                ),
            ],
          ),
          const SizedBox(height: 14),
          _linkField(c),
          if (link.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(link.error!, style: Cristal.ui(13, color: c.like)),
              ),
            ),
          for (final job in jobs) ...[const SizedBox(height: 16), job],
          const SizedBox(height: 16),
          Text(
            'Las descargas usan yt-dlp y quedan en tu carpeta, listas sin '
            'conexión.',
            style: Cristal.ui(13, weight: 500, color: c.text2, height: 1.35),
          ),
        ],
      ),
    );
  }

  static int _percent(double progress) => (progress * 100).round();

  Widget _audioJob(DownloadJob job) {
    final running =
        job.status == DownloadStatus.queued ||
        job.status == DownloadStatus.downloading;
    return _Job(
      icon: Icons.file_download_outlined,
      title: job.track.title,
      progress: running ? job.progress : null,
      detail: switch (job.status) {
        DownloadStatus.queued => 'En espera, audio',
        DownloadStatus.downloading => '${_percent(job.progress)} %, audio',
        DownloadStatus.cancelled => 'Cancelada',
        _ => job.error ?? 'Descarga fallida',
      },
      failed: job.status == DownloadStatus.failed,
      actionIcon: running ? Icons.close : Icons.refresh,
      actionLabel: running
          ? 'Cancelar descarga de ${job.track.title}'
          : 'Reintentar descarga de ${job.track.title}',
      onAction: () =>
          running ? app!.cancelDownload(job) : app!.retryDownload(job),
    );
  }

  Widget _linkField(Cristal c) => Container(
    height: 48,
    padding: const EdgeInsets.only(left: 16, right: 6),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: c.border),
    ),
    child: Row(
      children: [
        Icon(Icons.link, size: 18, color: c.text3),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: link.url,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onChanged: link.onChanged,
            onSubmitted: (_) => link.onStart(),
            style: Cristal.ui(14, weight: 500, color: c.text),
            decoration: InputDecoration(
              isCollapsed: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: 'Pegá el enlace de un vídeo',
              hintStyle: Cristal.ui(14, weight: 500, color: c.text3),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder(
          valueListenable: link.url,
          builder: (context, value, _) => ModernOutlineButton(
            label: 'Descargar',
            primary: true,
            height: 36,
            radius: 18,
            fontSize: 14,
            padding: 14,
            onPressed: value.text.trim().isEmpty ? null : link.onStart,
          ),
        ),
      ],
    ),
  );
}

class _Job extends StatelessWidget {
  const _Job({
    required this.icon,
    required this.title,
    required this.progress,
    required this.detail,
    required this.failed,
    required this.actionLabel,
    required this.onAction,
    this.actionIcon = Icons.close,
  });

  final IconData icon, actionIcon;
  final String title, detail, actionLabel;
  final double? progress;
  final bool failed;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: c.text2),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(14, weight: 700, color: c.text),
              ),
            ),
            if (onAction != null)
              ModernIconButton(
                icon: actionIcon,
                tooltip: actionLabel,
                size: 16,
                onPressed: onAction,
              ),
          ],
        ),
        if (progress != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              color: c.accent,
              backgroundColor: c.glassHover,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          detail,
          style: Cristal.mono(
            12,
            color: failed ? c.like : c.text2,
            tracking: 0,
          ),
        ),
      ],
    );
  }
}
