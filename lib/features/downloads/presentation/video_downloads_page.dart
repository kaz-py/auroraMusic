import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/downloads/presentation/video_download_job.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_theme.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/sources/data/yt_dlp_source.dart';

class VideoDownloadsPage extends StatefulWidget {
  const VideoDownloadsPage({
    super.key,
    required this.source,
    required this.supportDirectory,
  });

  final SourceBackend source;
  final Directory supportDirectory;

  @override
  State<VideoDownloadsPage> createState() => VideoDownloadJobsPageState();
}

class VideoDownloadJobsPageState extends State<VideoDownloadsPage> {
  final _url = TextEditingController();
  final _jobs = <VideoDownloadJob>[];
  String? _validationError;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Uri? _validate(String value) {
    try {
      return YtDlpSource.validateVideoUrl(value);
    } on ArgumentError catch (error) {
      _validationError = error.message?.toString();
      return null;
    }
  }

  Future<void> _start() async {
    final uri = _validate(_url.text);
    if (uri == null) {
      setState(() {});
      return;
    }
    final id = uri.host == 'youtu.be'
        ? uri.pathSegments.single
        : uri.path == '/watch'
        ? uri.queryParameters['v']!
        : uri.pathSegments.last;
    if (_jobs.any((job) => job.active && job.id.startsWith('$id-'))) {
      setState(() => _validationError = 'Este video ya se está descargando.');
      return;
    }
    final job = VideoDownloadJob(
      '$id-${DateTime.now().microsecondsSinceEpoch}',
      uri,
    );
    setState(() {
      _validationError = null;
      _jobs.insert(0, job);
      _url.clear();
    });
    final directory = Directory(
      p.join(widget.supportDirectory.path, 'downloads', 'videos'),
    );
    final destination = File(p.join(directory.path, '$id.video'));
    try {
      await directory.create(recursive: true);
      final root = await widget.supportDirectory.resolveSymbolicLinks();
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
      await widget.source.downloadVideo(
        uri,
        destination,
        jobId: job.id,
        onProgress: (value) {
          if (mounted && job.active) {
            setState(() => job.progress = value.clamp(0, 1));
          }
        },
      );
      if (!mounted) return;
      final matches = await directory
          .list(followLinks: false)
          .where(
            (entry) =>
                entry is File && p.basenameWithoutExtension(entry.path) == id,
          )
          .toList();
      setState(() {
        job.active = false;
        job.progress = 1;
        job.path = matches.length == 1 ? matches.single.path : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        job.active = false;
        job.error = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _cancel(VideoDownloadJob job) async {
    try {
      await widget.source.cancel(job.id);
      if (mounted) setState(() => job.active = false);
    } catch (_) {
      if (mounted) {
        setState(() => job.error = 'No se pudo cancelar la descarga.');
      }
    }
  }

  String get _folder =>
      p.join(widget.supportDirectory.path, 'downloads', 'videos');

  Future<void> _openFolder() async {
    final directory = _folder;
    if (Platform.isWindows || Platform.isLinux) {
      await Directory(directory).create(recursive: true);
      await Process.start(Platform.isWindows ? 'explorer.exe' : 'xdg-open', [
        directory,
      ], runInShell: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = VideoDownloadsPageData(
      url: _url,
      jobs: List.unmodifiable(_jobs),
      validationError: _validationError,
      folder: _folder,
      canOpenFolder: Platform.isWindows || Platform.isLinux,
      onUrlChanged: (_) => setState(() => _validationError = null),
      onStart: _start,
      onCancel: _cancel,
      onOpenFolder: _openFolder,
    );
    return videoDownloadsThemes[themeKindOf(context)]!.buildPage(context, data);
  }
}
