import 'package:flutter/material.dart';

import 'package:aurora_music/features/downloads/presentation/video_download_job.dart';

/// State and callbacks the video downloads page hands to the current theme.
class VideoDownloadsPageData {
  const VideoDownloadsPageData({
    required this.url,
    required this.jobs,
    required this.validationError,
    required this.folder,
    required this.canOpenFolder,
    required this.onUrlChanged,
    required this.onStart,
    required this.onCancel,
    required this.onOpenFolder,
  });

  /// Link field controller.
  final TextEditingController url;

  /// Downloads, newest first.
  final List<VideoDownloadJob> jobs;
  final String? validationError;

  /// Destination folder path and whether the platform can open it.
  final String folder;
  final bool canOpenFolder;
  final ValueChanged<String> onUrlChanged;
  final VoidCallback onStart;
  final ValueChanged<VideoDownloadJob> onCancel;
  final VoidCallback onOpenFolder;
}
