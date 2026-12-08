import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_photo_menu.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_dialog.dart';
import 'package:aurora_music/features/import/presentation/spotify_match_dialog.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';

/// Lets the user pick a sleep-timer duration (0 = disable).
Future<void> showSleepTimerSheet(
  BuildContext context,
  AppController controller,
) async {
  final value = await showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    builder: (context) => SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Temporizador de sueño',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ),
          for (final minutes in [0, 15, 30, 45, 60])
            ListTile(
              leading: const Icon(Icons.bedtime_outlined),
              title: Text(minutes == 0 ? 'Desactivar' : '$minutes minutos'),
              onTap: () => Navigator.pop(context, minutes),
            ),
          const SizedBox(height: 20),
        ],
      ),
    ),
  );
  if (value != null) {
    controller.setSleepTimer(value == 0 ? null : Duration(minutes: value));
  }
}

/// Asks for a name and creates the playlist, then offers to add a photo.
Future<void> createPlaylistFlow(
  BuildContext context,
  AppController controller,
) async {
  final name = await askText(context, 'Crear lista', 'Nombre de la lista');
  if (name == null) return;
  await controller.createPlaylist(name);
  final created = controller.playlists
      .where((p) => p.name == name.trim())
      .lastOrNull;
  if (created == null || !context.mounted) return;
  // Optional step: offer the photo right after creating.
  showUndoSnackBar(
    ScaffoldMessenger.of(context),
    Text('Lista «${created.name}» creada'),
    label: 'Añadir foto',
    onAction: () => changePlaylistPhoto(context, controller, created),
    duration: const Duration(seconds: 6),
  );
}

/// Asks where to add [track]: an existing playlist or a new one.
Future<void> addToPlaylistFlow(
  BuildContext context,
  AppController controller,
  Track track,
) async {
  final id = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (context) => SizedBox(
      height: math.min(MediaQuery.sizeOf(context).height * .6, 420),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Añadir a una lista',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Crear una lista'),
            onTap: () => Navigator.pop(context, '__new__'),
          ),
          Expanded(
            child: ListView(
              children: controller.playlists
                  .map(
                    (p) => ListTile(
                      leading: const Icon(Icons.queue_music),
                      title: Text(p.name),
                      onTap: () => Navigator.pop(context, p.id),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (id == '__new__') {
    final name = await askText(context, 'Crear lista', 'Nombre de la lista');
    if (name != null) {
      await controller.createPlaylist(name);
      final created = controller.playlists
          .where((p) => p.name == name)
          .lastOrNull;
      if (created != null) controller.addToPlaylist(created, track);
    }
  } else if (id != null) {
    final p = controller.playlists.where((p) => p.id == id).firstOrNull;
    if (p != null) controller.addToPlaylist(p, track);
  }
}

/// Imports a playlist from a pasted link.
Future<void> importPlaylistFlow(
  BuildContext context,
  AppController controller,
) async {
  final url = await askText(context, 'Importar lista', 'Enlace de la lista');
  if (url != null) controller.importPlaylist(url);
}

/// Spotify import flow: source dialog, fetch/pick, review and import.
Future<void> importSpotifyFlow(
  BuildContext context,
  AppController controller,
) async {
  controller.clearError();
  final source = await SpotifyImportSourceDialog.show(context);
  if (source == null || !context.mounted) return;
  SpotifyImportResult? result;
  if (source.link != null) {
    final fetched = await controller.fetchSpotifyLink(source.link!);
    if (!context.mounted) return;
    if (fetched != null) {
      result = SpotifyImportResult(playlists: [fetched.playlist], skipped: 0);
      if (fetched.truncated) {
        showUndoSnackBar(
          ScaffoldMessenger.maybeOf(context),
          const Text(
            'Spotify solo dejó leer las primeras 100 canciones sin iniciar sesión.',
          ),
        );
      }
    }
  } else {
    result = await controller.pickSpotifyImport();
  }
  if (!context.mounted) return;
  if (result == null) {
    if (controller.error != null) {
      showUndoSnackBar(
        ScaffoldMessenger.maybeOf(context),
        Text(controller.error!),
      );
      controller.clearError();
    }
    return;
  }
  await SpotifyImportDialog.show(
    context,
    result: result,
    onImport: controller.importSpotifyPlaylists,
  );
  if (!context.mounted || controller.error == null) return;
  showUndoSnackBar(ScaffoldMessenger.maybeOf(context), Text(controller.error!));
  controller.clearError();
}

/// Manual YouTube match dialog for a pending Spotify track.
Future<void> matchSpotifyFlow(
  BuildContext context,
  AppController controller,
  Track track,
) => SpotifyMatchDialog.show(
  context,
  track: track,
  onSearch: () => controller.findSpotifyMatches(track),
  onSave: (match, {required play}) =>
      controller.matchSpotifyTrack(track.id, match, play: play),
);

/// Single-field text prompt; returns the trimmed text or null when cancelled.
Future<String?> askText(
  BuildContext context,
  String title,
  String label, {
  String initial = '',
}) async {
  final input = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: input,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
        maxLength: label.contains('Enlace') ? 2048 : 120,
        onSubmitted: (value) {
          if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (input.text.trim().isNotEmpty) {
              Navigator.pop(context, input.text.trim());
            }
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  // The dialog exit animation can still reference its controller.
  Future<void>.delayed(const Duration(milliseconds: 300), input.dispose);
  return result;
}

/// Yes/no confirmation dialog; false when dismissed.
Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String message, {
  String confirmLabel = 'Confirmar',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;
