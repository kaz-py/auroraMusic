import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_remove_dialog.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_files.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_format.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_panel.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_downloads_scaffold.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// "Descargas locales" tab of the Modern board.
class ModernLocalDownloads extends StatefulWidget {
  const ModernLocalDownloads({super.key, required this.data});

  final DownloadsPageData data;

  @override
  State<ModernLocalDownloads> createState() => _ModernLocalDownloadsState();
}

class _ModernLocalDownloadsState extends State<ModernLocalDownloads> {
  final _url = TextEditingController();
  bool _filtering = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.data.videos.start(_url.text)) _url.clear();
  }

  void _toggleFilter() {
    if (_filtering) widget.data.onFilter('');
    setState(() => _filtering = !_filtering);
  }

  @override
  Widget build(BuildContext context) {
    final videos = widget.data.videos;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.data.controller, videos]),
      builder: (context, _) => ModernDownloadsScaffold(
        videoTab: false,
        onSection: widget.data.onSection,
        files: _files(context, widget.data.controller),
        panel: (hide) => ModernDownloadsPanel(
          link: ModernVideoLink(
            url: _url,
            error: videos.error,
            onChanged: (_) => videos.clearError(),
            onStart: _start,
          ),
          videos: videos.jobs,
          app: widget.data.controller,
          onCancelVideo: videos.cancel,
          onHide: hide,
        ),
      ),
    );
  }

  Widget _files(BuildContext context, AppController c) {
    final complete = c.downloads
        .where((job) => job.status == DownloadStatus.completed)
        .toList();
    final filter = widget.data.filter.toLowerCase();
    final rows = [
      for (final job in complete)
        if ('${job.track.title} ${job.track.artist} ${job.track.album ?? ''} '
                '${modernFileFormat(_path(job))}'
            .toLowerCase()
            .contains(filter))
          job,
    ];
    final count = complete.length == 1
        ? '1 archivo'
        : '${complete.length} archivos';
    final kept = c.canConfigureDownloadDirectory
        ? ', ${complete.length == 1 ? 'guardado' : 'guardados'} en Opus o M4A '
              'tal cual'
        : '';
    const gap = SizedBox(height: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ModernFolderBar(
          path: modernFolderLabel(c.downloadsDirectoryPath),
          summary: '$count$kept',
          onOpen: c.openDownloadDirectory,
          showChange: c.canConfigureDownloadDirectory,
          changing: c.configuringDownloadDirectory,
          onChange: c.configuringDownloadDirectory
              ? null
              : c.chooseDownloadDirectory,
        ),
        if (_filtering) ...[gap, _filterField(context)],
        gap,
        ModernFilesHeader(
          trailing: ModernIconButton(
            icon: _filtering ? Icons.search_off : Icons.search,
            tooltip: _filtering ? 'Quitar filtro' : 'Filtrar descargas',
            onPressed: _toggleFilter,
          ),
        ),
        if (rows.isEmpty) ...[
          gap,
          ModernFilesNote(
            complete.isEmpty
                ? 'Aún no hay descargas. Elige Descargar audio en el menú de '
                      'una canción.'
                : 'Sin archivos para esta selección.',
          ),
        ],
        for (final job in rows) ...[gap, _row(context, c, job)],
      ],
    );
  }

  static String? _path(DownloadJob job) => job.localPath ?? job.track.localPath;

  Widget _row(BuildContext context, AppController c, DownloadJob job) {
    void play() => c.playTrack(job.track.copyWith(localPath: job.localPath));
    return ModernFileRow(
      key: ValueKey(job.id),
      cover: SizedBox.square(
        dimension: 44,
        child: Artwork(
          track: job.track,
          artworkContext: ArtworkContext.thumbnailCompact,
          radius: 8,
        ),
      ),
      title: job.track.title,
      subtitle: job.track.artist,
      album: job.track.album,
      format: modernFileFormat(_path(job)),
      size: modernSizeLabel(widget.data.sizes[_path(job)]),
      onTap: play,
      action: PopupMenuButton<VoidCallback>(
        tooltip: 'Más acciones de ${job.track.title}',
        padding: EdgeInsets.zero,
        iconSize: 18,
        icon: Icon(Icons.more_horiz, color: Cristal.of(context).text2),
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(value: play, child: const Text('Reproducir')),
          PopupMenuItem(
            value: () => confirmRemoveDownload(context, c, job),
            child: const Text('Eliminar archivo descargado'),
          ),
        ],
      ),
    );
  }

  Widget _filterField(BuildContext context) {
    final c = Cristal.of(context);
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: color),
    );
    return TextFormField(
      initialValue: widget.data.filter,
      autofocus: true,
      onChanged: widget.data.onFilter,
      style: Cristal.ui(14, weight: 500, color: c.text),
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        hintText: 'Filtrar por pista o formato',
        enabledBorder: border(c.border),
        focusedBorder: border(c.accent),
      ),
    );
  }
}
