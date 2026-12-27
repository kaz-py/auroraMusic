import 'package:flutter/material.dart';

import 'package:aurora_music/shared/widgets/mini_player_model.dart';

class MiniDownloadButton extends StatelessWidget {
  const MiniDownloadButton({
    super.key,
    required this.state,
    required this.actions,
    required this.color,
  });

  final MiniPlayerState state;
  final MiniPlayerActions actions;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (state.download) {
      MiniDownload.available => (
        'Descargar canción',
        Icons.file_download_outlined,
      ),
      MiniDownload.downloading => ('Descargando', Icons.downloading_rounded),
      MiniDownload.downloaded => ('Descargada', Icons.download_done_rounded),
      MiniDownload.unavailable => (
        'Descarga no disponible',
        Icons.file_download_off_outlined,
      ),
    };
    return TooltipTheme(
      // Leave long presses to the song menu on touch screens.
      data: TooltipTheme.of(
        context,
      ).copyWith(triggerMode: TooltipTriggerMode.manual),
      child: SizedBox.square(
        dimension: 44,
        child: IconButton(
          tooltip: label,
          onPressed: state.download == MiniDownload.available
              ? actions.download
              : null,
          color: color,
          disabledColor: state.download == MiniDownload.unavailable
              ? color.withValues(alpha: .65)
              : color,
          icon: Icon(icon, size: 21),
        ),
      ),
    );
  }
}
