import 'dart:io';

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/downloads/application/video_downloads_controller.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_theme.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

class VideoDownloadsPage extends StatefulWidget {
  const VideoDownloadsPage({
    super.key,
    required this.source,
    required this.supportDirectory,
    this.videos,
    this.app,
    this.onSection,
  });

  final SourceBackend source;
  final Directory supportDirectory;

  /// Shared download list; without it the page keeps its own.
  final VideoDownloadsController? videos;

  /// Gives access to the audio downloads some themes show alongside.
  final AppController? app;
  final ValueChanged<int>? onSection;

  @override
  State<VideoDownloadsPage> createState() => VideoDownloadJobsPageState();
}

class VideoDownloadJobsPageState extends State<VideoDownloadsPage> {
  final _url = TextEditingController();
  late final VideoDownloadsController _videos =
      widget.videos ??
      VideoDownloadsController(
        source: widget.source,
        supportDirectory: widget.supportDirectory,
      );

  @override
  void dispose() {
    _url.dispose();
    if (widget.videos == null) _videos.dispose();
    super.dispose();
  }

  void _start() {
    if (_videos.start(_url.text)) _url.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _videos,
    builder: (context, _) =>
        videoDownloadsThemes[themeKindOf(context)]!.buildPage(
          context,
          VideoDownloadsPageData(
            url: _url,
            jobs: _videos.jobs,
            validationError: _videos.error,
            folder: _videos.folder,
            canOpenFolder: _videos.canOpenFolder,
            videos: _videos,
            app: widget.app,
            onSection: widget.onSection,
            onUrlChanged: (_) {
              _videos.clearError();
              setState(() {});
            },
            onStart: _start,
            onCancel: _videos.cancel,
            onOpenFolder: _videos.openFolder,
          ),
        ),
  );
}
