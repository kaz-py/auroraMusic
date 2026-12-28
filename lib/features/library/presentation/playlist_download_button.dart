import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';

class PlaylistDownloadButton extends StatelessWidget {
  const PlaylistDownloadButton({
    super.key,
    required this.controller,
    required this.playlistId,
    required this.tracks,
    this.modern = false,
  });

  final AppController controller;
  final String playlistId;
  final List<Track> tracks;
  final bool modern;

  @override
  Widget build(BuildContext context) {
    final remaining = {for (final t in tracks) t.id};
    final total = remaining.length;
    for (final track in tracks) {
      if (track.isLocal) remaining.remove(track.id);
    }
    var active = false;
    var retry = false;
    var progress = 0.0;
    for (final job in controller.downloads) {
      if (job.status == DownloadStatus.completed) {
        remaining.remove(job.track.id);
      } else if (job.playlistId == playlistId) {
        if (job.isActive) {
          active = true;
          progress += job.progress;
        } else if (remaining.contains(job.track.id)) {
          retry = true;
        }
      }
    }
    final done = remaining.isEmpty && !active;
    final completed = total - remaining.length;
    final percent = total == 0
        ? 0
        : ((completed + progress) * 100 / total).floor();
    final label = active
        ? 'Cancelar · $completed/$total ($percent%)'
        : done && total > 0
        ? 'Lista descargada'
        : retry
        ? 'Reintentar lista'
        : 'Descargar lista';
    final icon = active
        ? Icons.cancel_outlined
        : done && total > 0
        ? Icons.download_done
        : retry
        ? Icons.refresh
        : Icons.file_download_outlined;
    final VoidCallback? onPressed = active
        ? () => controller.cancelPlaylistDownload(playlistId)
        : done
        ? null
        : () => controller.downloadPlaylist(playlistId, tracks);
    if (modern) {
      return ModernOutlineButton(
        label: label,
        icon: icon,
        height: 48,
        onPressed: onPressed,
      );
    }
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
    );
  }
}
