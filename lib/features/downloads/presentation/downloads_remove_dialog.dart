import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';

/// Asks before deleting the downloaded file of [job], then removes it.
Future<void> confirmRemoveDownload(
  BuildContext context,
  AppController controller,
  DownloadJob job,
) async {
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
