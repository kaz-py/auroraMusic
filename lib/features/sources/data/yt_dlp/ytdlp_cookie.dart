import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';

/// Reads, validates and swaps the optional Netscape cookie session.
class YtDlpCookieStore {
  YtDlpCookieStore(this._context);

  final YtDlpContext _context;

  String? get file => _context.preferences.getString('cookieFile');

  Future<void> configure(String? path) async {
    if (_context.activeOperations > 0 || _context.changingCookie) {
      throw StateError(
        'Espera a que terminen las búsquedas o descargas antes de cambiar la sesión.',
      );
    }
    _context.changingCookie = true;
    try {
      if (path == null) {
        await _context.preferences.remove('cookieFile');
        return;
      }
      final absolute = await validate(path);
      await _context.preferences.setString('cookieFile', absolute);
    } finally {
      _context.changingCookie = false;
    }
  }

  Future<String> validate(String path) async {
    final file = File(path).absolute;
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw StateError(
        'El archivo de sesión no está disponible. Impórtalo nuevamente.',
      );
    }
    final length = await file.length();
    if (length == 0 || length > 1024 * 1024) {
      throw ArgumentError(
        'El archivo de sesión debe ocupar como máximo 1 MiB.',
      );
    }
    final String text;
    try {
      text = await file.readAsString();
    } on FormatException {
      throw ArgumentError(
        'El archivo de sesión tiene un formato inválido. Expórtalo nuevamente.',
      );
    }
    final lines = const LineSplitter().convert(text);
    if (lines.isEmpty ||
        !const {
          '# Netscape HTTP Cookie File',
          '# HTTP Cookie File',
        }.contains(lines.first)) {
      throw ArgumentError('Usa un archivo de cookies en formato Netscape.');
    }
    // Validate without including any cookie value in errors or diagnostics.
    var youtubeRows = 0;
    for (var line in lines.skip(1)) {
      if (line.startsWith('#HttpOnly_')) line = line.substring(10);
      if (line.trim().isEmpty || line.startsWith('#')) continue;
      final fields = line.split('\t');
      if (fields.length != 7 ||
          fields[0].isEmpty ||
          !const {'TRUE', 'FALSE'}.contains(fields[1]) ||
          fields[0].startsWith('.') != (fields[1] == 'TRUE') ||
          !const {'TRUE', 'FALSE'}.contains(fields[3]) ||
          (fields[4].isNotEmpty && int.tryParse(fields[4]) == null)) {
        throw ArgumentError(
          'El archivo de sesión tiene un formato inválido. Expórtalo nuevamente.',
        );
      }
      if (const {'youtube.com', '.youtube.com'}.contains(fields[0])) {
        youtubeRows++;
      }
    }
    if (youtubeRows == 0) {
      throw ArgumentError(
        'El archivo de sesión debe incluir cookies de YouTube.',
      );
    }
    return file.path;
  }
}
