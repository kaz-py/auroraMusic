import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:aurora_music/features/sources/data/ytdlp_updater.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';

/// Locates the yt-dlp tools and keeps the Windows nightly up to date.
class YtDlpToolManager {
  YtDlpToolManager({
    required YtDlpContext context,
    required Future<String> Function(String, Map<String, Object?>) invokeNative,
    String? Function(String name)? findOnPath,
  }) : _context = context,
       _invokeNative = invokeNative,
       _findOnPath = findOnPath ?? _onPath;

  final YtDlpContext _context;
  final Future<String> Function(String, Map<String, Object?>) _invokeNative;

  /// Locates a tool in `PATH`; injectable so tests stay hermetic on machines
  /// that have yt-dlp installed system-wide.
  final String? Function(String name) _findOnPath;

  bool get updatingTools => _context.updateTask != null;

  static bool get isDesktop => Platform.isWindows || Platform.isLinux;

  // `.exe` on Windows; the extensionless binary on Linux.
  static String _exe(String name) => Platform.isWindows ? '$name.exe' : name;

  // Deno is optional on Linux: yt-dlp uses another JS runtime when available.
  static List<String> get _requiredTools => [
    _exe('yt-dlp'),
    if (Platform.isWindows) 'deno.exe',
  ];

  static bool _hasTools(String directory) =>
      _requiredTools.every((n) => File(p.join(directory, n)).existsSync());

  // Linux: system tools (for example, `apt install yt-dlp`).
  static String? _onPath(String name) {
    for (final directory in (Platform.environment['PATH'] ?? '').split(':')) {
      final file = p.join(directory, name);
      if (directory.isNotEmpty && File(file).existsSync()) return file;
    }
    return null;
  }

  String? get toolDirectory {
    final configured = _context.preferences.getString('toolDirectory');
    if (configured != null) return configured;
    if (!isDesktop) return null;
    final adjacent = p.join(p.dirname(Platform.resolvedExecutable), 'tools');
    if (_hasTools(adjacent)) return adjacent;
    final system = Platform.isLinux ? _findOnPath('yt-dlp') : null;
    return system != null && _hasTools(p.dirname(system))
        ? p.dirname(system)
        : null;
  }

  Future<void> configureToolDirectory(String directory) async {
    final absolute = Directory(directory).absolute.path;
    for (final name in _requiredTools) {
      if (!await File(p.join(absolute, name)).exists()) {
        throw StateError('Falta $name en la carpeta.');
      }
    }
    await _context.preferences.setString('toolDirectory', absolute);
    if (_context.updateDirectory != null) {
      _configureUpdater();
      final recovered = await _context.updater!.recoverPendingInstallation();
      _context.toolsRecoveryFailed =
          recovered.status == YtDlpUpdateStatus.failed;
      if (_context.toolsRecoveryFailed) {
        throw StateError(recovered.error ?? 'No se pudo recuperar yt-dlp.');
      }
    }
  }

  Future<void> initializeUpdates({
    required bool Function() isPlaybackActive,
    required void Function() onStatusChanged,
  }) async {
    _context.playbackActive = isPlaybackActive;
    _context.onUpdate = onStatusChanged;
    _context.updateDirectory = await getApplicationSupportDirectory();
    if (!_context.isAndroid && Platform.isWindows && toolDirectory != null) {
      _configureUpdater();
      final recovered = await _context.updater!.recoverPendingInstallation();
      if (recovered.status == YtDlpUpdateStatus.failed) {
        _context.toolsRecoveryFailed = true;
        throw StateError(
          recovered.error ?? 'Repara la carpeta de yt-dlp antes de reproducir.',
        );
      }
    }
    _context.firstUpdate?.cancel();
    _context.updateTimer?.cancel();
    _context.firstUpdate = Timer(
      const Duration(seconds: 20),
      () => unawaited(checkForUpdates()),
    );
    _context.updateTimer = Timer.periodic(
      const Duration(hours: 6),
      (_) => unawaited(checkForUpdates()),
    );
  }

  void _configureUpdater() {
    final directory = toolDirectory;
    if (directory == null || _context.updateDirectory == null) return;
    final executable = File(p.join(directory, 'yt-dlp.exe'));
    if (_context.updater?.executable.path == executable.path) return;
    _context.updater = YtDlpUpdater(
      executable: executable,
      stateFile: File(
        p.join(
          _context.updateDirectory!.path,
          'yt-dlp-updates',
          '${sha256.convert(utf8.encode(p.normalize(executable.absolute.path).toLowerCase()))}.json',
        ),
      ),
      canUpdate: () =>
          !_context.disposed &&
          !_context.playbackActive() &&
          _context.activeOperations == 0,
    );
  }

  Future<void> checkForUpdates() {
    if (_context.disposed ||
        _context.playbackActive() ||
        _context.activeOperations > 0) {
      return Future.value();
    }
    return _context.updateTask ??= _checkForUpdates().whenComplete(() {
      _context.updateTask = null;
      _context.onUpdate();
    });
  }

  Future<void> _checkForUpdates() async {
    try {
      final YtDlpUpdateResult result;
      if (_context.isAndroid) {
        final data =
            jsonDecode(await _invokeNative('updateNightly', {})) as Map;
        result = YtDlpUpdateResult(
          YtDlpUpdateStatus.values.byName(data['status'] as String),
          version: data['version'] as String?,
          error: data['error'] as String?,
        );
      } else if (Platform.isWindows) {
        _configureUpdater();
        if (_context.updater == null) return;
        result = await _context.updater!.checkForUpdate();
      } else {
        return;
      }
      _context.toolUpdateMessage = switch (result.status) {
        YtDlpUpdateStatus.updated =>
          'yt-dlp nightly ${result.version} actualizado y verificado.',
        YtDlpUpdateStatus.upToDate =>
          'yt-dlp nightly ${result.version}: versión actual verificada.',
        YtDlpUpdateStatus.throttled =>
          'Nightly: se comprueba como máximo una vez cada 24 horas.',
        YtDlpUpdateStatus.deferred =>
          'Actualización pospuesta hasta que termine la reproducción o la solicitud.',
        YtDlpUpdateStatus.failed =>
          result.error ??
              'No se pudo actualizar yt-dlp; se conserva la versión anterior.',
      };
    } catch (_) {
      _context.toolUpdateMessage =
          'No se pudo comprobar nightly. La versión instalada se conserva.';
    }
  }
}
