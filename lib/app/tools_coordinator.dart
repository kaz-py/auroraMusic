import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';

/// YouTube session, tools, diagnostics and cache cleanup.
class ToolsCoordinator {
  ToolsCoordinator(this.ctx);

  final AppContext ctx;

  AppState get state => ctx.state;

  bool get canConfigureDownloadDirectory =>
      Platform.isWindows || Platform.isLinux;

  Future<void> clearPlaybackCache() async {
    if (state.busy || state.clearingPlaybackCache) return;
    state.clearingPlaybackCache = true;
    state.playbackCacheMessage = null;
    ctx.notify();
    try {
      final removed = await ctx.source.clearPlaybackCache(
        protectedPath: state.loadedAudioInput,
      );
      state.playbackCacheMessage = removed == 0
          ? 'No hay archivos temporales que limpiar. La canción actual se conserva.'
          : 'Caché limpiada: ${(removed / (1024 * 1024)).toStringAsFixed(1)} MB liberados. La canción actual se conserva.';
    } catch (exception) {
      ctx.report(exception);
    } finally {
      state.clearingPlaybackCache = false;
      ctx.notify();
    }
  }

  Future<void> importYouTubeSession() async {
    if (state.sessionBusy) return;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt'],
        dialogTitle: 'Importar cookies.txt de tu sesión de YouTube',
      );
      if (files.isEmpty || files.first.path == null || state.disposed) return;
      await configureYouTubeSession(File(files.first.path!));
    } catch (exception) {
      ctx.report(exception);
    }
  }

  Future<void> configureYouTubeSession(File selected) async {
    if (state.sessionBusy || state.disposed) return;
    state.sessionBusy = true;
    ctx.notify();
    File? copy;
    try {
      if (await selected.length() > 1024 * 1024) {
        throw ArgumentError(
          'El archivo de sesión debe ocupar como máximo 1 MiB.',
        );
      }
      final bytes = await selected.readAsBytes();
      if (bytes.isEmpty || bytes.length > 1024 * 1024) {
        throw ArgumentError(
          'El archivo de sesión debe ocupar como máximo 1 MiB.',
        );
      }
      final directory = Directory(p.join(ctx.supportDirectory.path, 'session'));
      await directory.create(recursive: true);
      final root = await ctx.supportDirectory.resolveSymbolicLinks();
      final target = await directory.resolveSymbolicLinks();
      if (!p.isWithin(root, target)) {
        throw StateError('La carpeta de sesión está fuera de Aurora.');
      }
      copy = File(
        p.join(
          target,
          'youtube-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(0x100000000)}.txt',
        ),
      );
      await copy.writeAsBytes(bytes, flush: true);
      final previous = ctx.source.cookieFile;
      await ctx.source.configureCookieFile(copy.path);
      copy = null;
      if (previous != selected.absolute.path) {
        await deleteSessionFile(previous);
      }
      state.error = null;
      state.diagnostics =
          'Sesión de YouTube importada. Puedes volver a intentar la búsqueda.';
    } catch (exception) {
      if (copy != null && await copy.exists()) await copy.delete();
      ctx.report(exception);
    } finally {
      state.sessionBusy = false;
      ctx.notify();
    }
  }

  Future<void> clearYouTubeSession() async {
    if (state.sessionBusy || state.disposed) return;
    state.sessionBusy = true;
    ctx.notify();
    try {
      final previous = ctx.source.cookieFile;
      await ctx.source.configureCookieFile(null);
      await deleteSessionFile(previous);
      state.diagnostics = 'Sesión de YouTube eliminada de Aurora.';
      ctx.notify();
    } catch (exception) {
      ctx.report(exception);
    } finally {
      state.sessionBusy = false;
      ctx.notify();
    }
  }

  Future<void> deleteSessionFile(String? path) async {
    if (path == null) return;
    final file = File(path);
    if (await FileSystemEntity.type(path, followLinks: false) !=
        FileSystemEntityType.file) {
      return;
    }
    final root = await ctx.supportDirectory.resolveSymbolicLinks();
    final directory = p.join(root, 'session');
    final target = await file.resolveSymbolicLinks();
    if (p.isWithin(directory, target)) await File(target).delete();
  }

  Future<void> configureTools() async {
    if (!canConfigureDownloadDirectory) {
      await runDiagnostics();
      return;
    }
    try {
      final directory = await FilePicker.getDirectoryPath(
        dialogTitle: Platform.isWindows
            ? 'Carpeta con yt-dlp.exe y deno.exe'
            : 'Carpeta con yt-dlp',
      );
      if (directory == null) return;
      await ctx.source.configureToolDirectory(directory);
      await ctx.preferences.setString('toolDirectory', directory);
      await runDiagnostics();
    } catch (exception) {
      ctx.report(exception);
    }
  }

  Future<void> runDiagnostics() async {
    state.diagnosing = true;
    ctx.notify();
    try {
      state.diagnostics = await ctx.source.diagnose();
    } catch (exception) {
      state.diagnostics = exception.toString();
    } finally {
      state.diagnosing = false;
      ctx.notify();
    }
  }

  Future<void> clearCache() async {
    try {
      if (state.processingDownloads) {
        throw StateError(
          'Espera a que terminen las descargas antes de limpiar la caché.',
        );
      }
      final directory = Directory(p.join(ctx.supportDirectory.path, 'cache'));
      if (await directory.exists()) {
        final root = await ctx.supportDirectory.resolveSymbolicLinks();
        final target = await directory.resolveSymbolicLinks();
        if (!p.isWithin(root, target)) {
          throw StateError('La caché está fuera de la carpeta de Aurora.');
        }
        await Directory(target).delete(recursive: true);
      }
      final downloadsDirectory = Directory(
        p.join(ctx.supportDirectory.path, 'downloads'),
      );
      if (await downloadsDirectory.exists()) {
        final root = await downloadsDirectory.resolveSymbolicLinks();
        await for (final entry in downloadsDirectory.list(followLinks: false)) {
          if (entry is! Directory ||
              !p.basename(entry.path).startsWith('.aurora-')) {
            continue;
          }
          final target = await entry.resolveSymbolicLinks();
          if (p.isWithin(root, target)) {
            await Directory(target).delete(recursive: true);
          }
        }
      }
      for (final key
          in ctx.preferences
              .getKeys()
              .where((key) => key.startsWith('palette_'))
              .toList()) {
        await ctx.preferences.remove(key);
      }
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      state.diagnostics =
          'Caché temporal eliminada. Tu biblioteca y descargas se conservaron.';
      ctx.notify();
    } catch (exception) {
      ctx.report(exception);
    }
  }
}
