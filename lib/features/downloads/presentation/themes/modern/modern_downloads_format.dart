import 'dart:io';

import 'package:path/path.dart' as p;

const _mega = 1024 * 1024;

/// "5,2 MB", "28 MB" or "640 KB", as the board writes sizes.
String modernSizeLabel(int? bytes) {
  if (bytes == null) return '—';
  if (bytes < 1024) return '$bytes B';
  if (bytes < _mega) return '${(bytes / 1024).round()} KB';
  final mega = bytes / _mega;
  return '${mega.toStringAsFixed(mega < 10 ? 1 : 0).replaceAll('.', ',')} MB';
}

/// Container shown in the format column, from the file extension.
String modernFileFormat(String? path) {
  final extension = path == null ? '' : p.extension(path);
  if (extension.isEmpty) return '—';
  final name = extension.substring(1).toLowerCase();
  return name == 'opus' ? 'Opus' : name.toUpperCase();
}

/// [path] with the home folder written as `~`.
String modernFolderLabel(String path) {
  final home = Platform.environment['HOME'];
  return home != null && home.isNotEmpty && p.isWithin(home, path)
      ? '~/${p.relative(path, from: home)}'
      : path;
}
