import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_theme.dart';
import 'dart:async';
import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/data/local_file_metadata.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';

class DownloadsStudioPage extends StatefulWidget {
  const DownloadsStudioPage({
    super.key,
    required this.controller,
    this.onSection,
  });
  final AppController controller;
  final ValueChanged<int>? onSection;
  @override
  State<DownloadsStudioPage> createState() => _DownloadsStudioPageState();
}

class _DownloadsStudioPageState extends State<DownloadsStudioPage> {
  Map<String, int> _sizes = {};
  String? _sizeSignature;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncSizes);
    _syncSizes();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncSizes);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DownloadsStudioPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncSizes);
      widget.controller.addListener(_syncSizes);
      _sizeSignature = null;
      _syncSizes();
    }
  }

  void _syncSizes() {
    final paths =
        widget.controller.downloads
            .where((j) => j.status == DownloadStatus.completed)
            .map((j) => j.localPath ?? j.track.localPath)
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();
    final signature = widget.controller.downloads
        .map(
          (j) => '${j.id}|${j.localPath ?? j.track.localPath}|${j.status.name}',
        )
        .join('\u0000');
    if (signature == _sizeSignature) return;
    _sizeSignature = signature;
    unawaited(
      localFileSizes(paths).then((sizes) {
        if (mounted && signature == _sizeSignature) {
          setState(() => _sizes = sizes);
        }
      }),
    );
  }

  int _tab = 0;
  String _filter = '';
  void _pending(String feature) => showUndoSnackBar(
    ScaffoldMessenger.maybeOf(context),
    Text('$feature: no implementado todavía.'),
  );

  @override
  Widget build(BuildContext context) =>
      downloadsThemes[themeKindOf(context)]!.buildPage(
        context,
        DownloadsPageData(
          controller: widget.controller,
          sizes: _sizes,
          tab: _tab,
          filter: _filter,
          onTab: (tab) => setState(() => _tab = tab),
          onFilter: (value) => setState(() => _filter = value),
          onPending: _pending,
          videos: widget.controller.videoDownloads,
          onSection: widget.onSection,
        ),
      );
}
