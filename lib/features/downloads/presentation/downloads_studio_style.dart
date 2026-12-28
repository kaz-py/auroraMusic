/// Shared styling helpers for the local downloads console.
library;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';

String downloadBytes(int size) => size >= 1024 * 1024
    ? '${(size / (1024 * 1024)).toStringAsFixed(1)} MB'
    : size >= 1024
    ? '${(size / 1024).toStringAsFixed(1)} KB'
    : '$size B';

/// Measured size label, or "No medido" when the file has not been measured.
String downloadSizeLabel(int? size) =>
    size == null ? 'No medido' : downloadBytes(size);

String downloadFormat(DownloadJob job) {
  final path = job.localPath ?? job.track.localPath;
  return path == null || p.extension(path).isEmpty
      ? 'FORMATO NO DISPONIBLE'
      : p.extension(path).substring(1).toUpperCase();
}

String downloadStatus(DownloadJob j) => switch (j.status) {
  DownloadStatus.queued => 'En espera',
  DownloadStatus.downloading => 'Descargando · ${(j.progress * 100).round()} %',
  DownloadStatus.completed => 'Disponible sin conexión',
  DownloadStatus.failed => 'Descarga fallida',
  DownloadStatus.cancelled => 'Cancelada',
};

Color downloadStatusColor(DownloadStatus s) => switch (s) {
  DownloadStatus.queued => Slush.lilac,
  DownloadStatus.downloading => Slush.blue,
  DownloadStatus.completed => Slush.mint,
  DownloadStatus.failed => Slush.orange,
  DownloadStatus.cancelled => Slush.yellow,
};

TextStyle downloadStamp({Color? color}) => TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w600,
  letterSpacing: .7,
  color: color,
);

Widget downloadPanel(
  BuildContext context, {
  required Widget child,
  bool nested = false,
}) {
  if (isSlush(context)) {
    final p = context.slush;
    final narrow = MediaQuery.sizeOf(context).width < Breakpoints.compact;
    return Container(
      padding: EdgeInsets.all(nested || narrow ? 16 : 24),
      decoration: BoxDecoration(
        color: nested ? p.raised : p.paper,
        borderRadius: BorderRadius.circular(
          nested ? SlushRadius.r16 : SlushRadius.r24,
        ),
        border: Border.fromBorderSide(p.borderSoft),
        boxShadow: nested ? null : p.shadows,
      ),
      child: child,
    );
  }
  return Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(2, 3))],
    ),
    child: child,
  );
}

Widget downloadWell(BuildContext context, {required Widget child}) => Container(
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: isSlush(context)
        ? context.slush.inset
        : Theme.of(context).colorScheme.surfaceContainerLowest,
    borderRadius: BorderRadius.circular(isSlush(context) ? SlushRadius.r16 : 4),
  ),
  child: child,
);

ButtonStyle? downloadIconStyle(BuildContext context) => isSlush(context)
    ? IconButton.styleFrom(
        minimumSize: const Size.square(SlushControl.touch),
        foregroundColor: context.slush.ink,
      )
    : null;
