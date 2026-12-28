import 'dart:async';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';

/// Adding, removing and reordering tracks from the local library.
extension JamControllerQueue on JamController {
  /// Adds tracks to the Jam. Returns false (and leaves [error]) when there is
  /// no permission. Long lists are sent in batches; watch [addProgress].
  bool addTracksBatch(List<Track> tracks, {JamAddMode mode = JamAddMode.end}) {
    if (!canAdd) {
      error = !active
          ? 'Únete a una Jam para añadir canciones.'
          : muted
          ? 'El anfitrión te silenció.'
          : 'El anfitrión no permite añadir canciones.';
      notifyChanged();
      return false;
    }
    error = null;
    final wire = <JamTrack>[];
    for (final t in tracks) {
      try {
        wire.add(JamTrack.fromTrack(t));
        bridge.remember(t);
      } on JamException {
        continue; // invalid data: not added
      }
    }
    cancelAddRequested = false;
    unawaited(() async {
      try {
        final result = await service.addMany(
          wire,
          mode: mode,
          onProgress: (p) {
            if (!disposed) addProgress.value = p;
          },
          cancelled: () => cancelAddRequested || disposed,
        );
        if (mode == JamAddMode.playNow && result.firstEntryId != null) {
          final entry = service.queue.firstWhere(
            (e) => e.id == result.firstEntryId,
          );
          if (service.isHost) {
            failStreak = 0;
            await playEntry(entry);
          }
        }
      } on JamException catch (failure) {
        error = friendly(failure);
        if (!disposed) addProgress.value = JamAddProgress(message: error);
      }
      notifyChanged();
    }());
    return true;
  }

  /// Adds a playlist from the local library (tracks resolved by id).
  Future<void> addPlaylist(
    MusicPlaylist playlist, {
    JamAddMode mode = JamAddMode.end,
  }) async {
    final byId = {for (final t in app.tracks) t.id: t};
    final found = [
      for (final id in playlist.trackIds)
        if (byId[id] != null) byId[id]!,
    ];
    if (found.isEmpty) {
      error = 'La playlist «${playlist.name}» no tiene canciones.';
      notifyChanged();
      return;
    }
    addTracks(found, mode: mode);
  }

  void cancelAdd() => cancelAddRequested = true;

  /// Adds a group suggestion with one tap.
  void addSuggestion(GroupSuggestion s) {
    try {
      service.addTrack(s.track);
      error = null;
    } on JamException catch (failure) {
      error = friendly(failure);
    }
    notifyChanged();
  }

  void add(Track track) {
    try {
      bridge.remember(track);
      service.addTrack(JamTrack.fromTrack(track));
      error = null;
    } on JamException catch (failure) {
      error = failure.message == 'rate'
          ? 'Espera unos segundos antes de agregar más canciones.'
          : failure.message;
    }
    notifyChanged();
  }

  void remove(JamQueueEntry entry) {
    try {
      service.remove(entry.id);
    } on JamException catch (failure) {
      error = friendly(failure);
    }
    notifyChanged();
  }

  void reorder(JamQueueEntry entry, int to) {
    try {
      service.reorder(entry.id, to);
    } on JamException catch (failure) {
      error = friendly(failure);
    }
    notifyChanged();
  }
}
