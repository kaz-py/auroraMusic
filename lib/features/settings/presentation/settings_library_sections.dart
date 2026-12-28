import 'package:flutter/material.dart';

import 'package:aurora_music/features/settings/presentation/offline_settings_panel.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_view_mode_tile.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';
import 'package:aurora_music/shared/widgets/spotify_import_entry.dart';

SettingsSection playlistViewSection(ShellSettingsContext ctx) =>
    SettingsSection(
      title: 'Vista de playlists',
      subtitle: 'Cómo se muestran tus listas',
      tab: 2,
      builder: () => [PlaylistViewModeTile(controller: ctx.controller)],
    );

SettingsSection storageSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Almacenamiento y biblioteca',
    subtitle: 'Tu música y descargas en este dispositivo',
    tab: 2,
    builder: () => [
      const Text('Carpeta de descargas'),
      const SizedBox(height: 8),
      SelectableText(c.downloadsDirectoryPath),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed:
                c.canConfigureDownloadDirectory &&
                    !c.configuringDownloadDirectory
                ? c.chooseDownloadDirectory
                : null,
            icon: const Icon(Icons.drive_file_move_outline),
            label: Text(
              c.configuringDownloadDirectory
                  ? 'Abriendo selector…'
                  : 'Cambiar carpeta',
            ),
          ),
          OutlinedButton.icon(
            onPressed: c.openDownloadDirectory,
            icon: const Icon(Icons.folder_open_outlined),
            label: const Text('Abrir carpeta'),
          ),
          OutlinedButton.icon(
            onPressed: c.importFiles,
            icon: const Icon(Icons.library_add_outlined),
            label: const Text('Importar archivos'),
          ),
          SpotifyImportEntry(controller: c),
        ],
      ),
      const SizedBox(height: 8),
      const Text('La carpeta se usa para las próximas descargas.'),
      if (c.source.supportsPlaybackCache) ...[
        const SizedBox(height: 20),
        Text(
          'Caché de reproducción',
          style: Theme.of(ctx.context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        const Text(
          'Hasta 512 MB. Los archivos antiguos se limpian automáticamente. Tus descargas y la canción actual se conservan.',
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: c.busy || c.clearingPlaybackCache
                ? null
                : c.clearPlaybackCache,
            icon: const Icon(Icons.cleaning_services_outlined),
            label: Text(
              c.clearingPlaybackCache ? 'Limpiando…' : 'Limpiar caché',
            ),
          ),
        ),
        if (c.playbackCacheMessage != null) ...[
          const SizedBox(height: 8),
          Text(c.playbackCacheMessage!),
        ],
      ],
    ],
  );
}

SettingsSection offlineSection(ShellSettingsContext ctx) => SettingsSection(
  title: 'Música sin conexión',
  subtitle: 'Descargas explícitas y archivos locales',
  tab: 2,
  builder: () => [
    OfflineSettingsPanel(
      controller: ctx.controller,
      onManage: ctx.onManageDownloads,
      onSearch: ctx.onSearch,
    ),
  ],
);
