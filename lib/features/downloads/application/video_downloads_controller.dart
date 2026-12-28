import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/sources/data/yt_dlp_source.dart';

/// One video download of this session.
class VideoDownloadJob {
  VideoDownloadJob(this.id, this.url);
  final String id;
  final Uri url;
  double progress = 0;
  String? path;

  /// Size of the finished file, when it could be measured.
  int? bytes;
  String? error;
  bool active = true;
}

/// Video downloads of this session, shared by every view that shows them.
class VideoDownloadsController extends ChangeNotifier {
  VideoDownloadsController({
    required this.source,
    required this.supportDirectory,
  });

  final SourceBackend source;
  final Directory supportDirectory;

  final _jobs = <VideoDownloadJob>[];
  String? _error;
  bool _disposed = false;

  /// Downloads, newest first.
  List<VideoDownloadJob> get jobs => List.unmodifiable(_jobs);

  /// Why the last link was rejected.
  String? get error => _error;

  String get folder => p.join(supportDirectory.path, 'downloads', 'videos');

  bool get canOpenFolder => Platform.isWindows || Platform.isLinux;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  /// Starts downloading [value]; false when the link is rejected.
  bool start(String value) {
    final Uri uri;
    try {
      uri = YtDlpSource.validateVideoUrl(value);
    } on ArgumentError catch (error) {
      _error = error.message?.toString();
      _notify();
      return false;
    }
    final id = uri.host == 'youtu.be'
        ? uri.pathSegments.single
        : uri.path == '/watch'
        ? uri.queryParameters['v']!
        : uri.pathSegments.last;
    if (_jobs.any((job) => job.active && job.id.startsWith('$id-'))) {
      _error = 'Este video ya se está descargando.';
      _notify();
      return false;
    }
    final job = VideoDownloadJob(
      '$id-${DateTime.now().microsecondsSinceEpoch}',
      uri,
    );
    _error = null;
    _jobs.insert(0, job);
    _notify();
    unawaited(_run(job, id));
    return true;
  }

  Future<void> _run(VideoDownloadJob job, String id) async {
    final directory = Directory(folder);
    final destination = File(p.join(directory.path, '$id.video'));
    try {
      await directory.create(recursive: true);
      final root = await supportDirectory.resolveSymbolicLinks();
      final actualDirectory = await directory.resolveSymbolicLinks();
      final relative = p.relative(actualDirectory, from: root);
      if (!p.isWithin(root, actualDirectory) ||
          relative == '..' ||
          relative.startsWith('..${p.separator}') ||
          await FileSystemEntity.type(destination.path, followLinks: false) !=
              FileSystemEntityType.notFound) {
        throw StateError('La carpeta o el archivo de destino no es seguro.');
      }
      final existing = await directory
          .list(followLinks: false)
          .where((entry) => p.basenameWithoutExtension(entry.path) == id)
          .isEmpty;
      if (!existing) throw StateError('Este video ya está descargado.');
      await source.downloadVideo(
        job.url,
        destination,
        jobId: job.id,
        onProgress: (value) {
          if (!job.active) return;
          job.progress = value.clamp(0, 1);
          _notify();
        },
      );
      if (_disposed) return;
      final matches = await directory
          .list(followLinks: false)
          .where(
            (entry) =>
                entry is File && p.basenameWithoutExtension(entry.path) == id,
          )
          .toList();
      job.path = matches.length == 1 ? matches.single.path : null;
      job.bytes = await _measure(job.path);
      job.active = false;
      job.progress = 1;
    } catch (error) {
      job.active = false;
      job.error = error.toString().replaceFirst('Bad state: ', '');
    }
    _notify();
  }

  Future<int?> _measure(String? path) async {
    if (path == null) return null;
    try {
      return await File(path).length();
    } on FileSystemException {
      return null;
    }
  }

  Future<void> cancel(VideoDownloadJob job) async {
    try {
      await source.cancel(job.id);
      job.active = false;
    } catch (_) {
      job.error = 'No se pudo cancelar la descarga.';
    }
    _notify();
  }

  Future<void> openFolder() async {
    if (!canOpenFolder) return;
    await Directory(folder).create(recursive: true);
    await Process.start(Platform.isWindows ? 'explorer.exe' : 'xdg-open', [
      folder,
    ], runInShell: false);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
