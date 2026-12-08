import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_panel.dart';

/// Settings entry that opens the Spotify importer without pulling a feature's
/// presentation into the settings layer.
class SpotifyImportEntry extends StatelessWidget {
  const SpotifyImportEntry({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => showSpotifyImportDialog(context, controller),
    icon: const Icon(Icons.library_music_outlined),
    label: const Text('Importar de Spotify'),
  );
}

Future<void> showSpotifyImportDialog(
  BuildContext context,
  AppController controller,
) => showDialog<void>(
  context: context,
  builder: (dialogContext) {
    final size = MediaQuery.sizeOf(dialogContext);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 720,
          maxHeight: size.height * .92,
        ),
        child: SizedBox(
          width: double.infinity,
          child: SpotifyImportPanel(controller: controller),
        ),
      ),
    );
  },
);
