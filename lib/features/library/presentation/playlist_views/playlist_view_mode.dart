import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';

enum PlaylistViewMode {
  normal('Normal'),
  cassettes('Casetes'),
  crate('Cajón de vinilos');

  const PlaylistViewMode(this.label);
  final String label;
}

const playlistViewModeKey = 'playlistViewMode';

/// Modo activo; el Ajuste lo cambia y las listas lo escuchan.
final ValueNotifier<PlaylistViewMode> playlistViewMode = ValueNotifier(
  PlaylistViewMode.normal,
);

/// Carga la preferencia guardada en [playlistViewMode].
void loadPlaylistViewMode(SharedPreferences prefs) {
  final saved = prefs.getString(playlistViewModeKey);
  playlistViewMode.value = PlaylistViewMode.values.firstWhere(
    (m) => m.name == saved,
    orElse: () => PlaylistViewMode.normal,
  );
}

Future<void> savePlaylistViewMode(
  SharedPreferences prefs,
  PlaylistViewMode mode,
) async {
  playlistViewMode.value = mode;
  await prefs.setString(playlistViewModeKey, mode.name);
}

/// Hasta 4 pistas de la playlist, para sus portadas.
List<Track> playlistCoverTracks(AppController c, MusicPlaylist p) =>
    c.tracks.where((t) => p.trackIds.contains(t.id)).take(4).toList();
