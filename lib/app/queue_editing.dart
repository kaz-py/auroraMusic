import 'dart:async';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/playback_controller.dart';
import 'package:aurora_music/app/session_store.dart';

/// User-driven queue edits: add, play next, remove, reorder, shuffle and
/// repeat.
class QueueEditing {
  QueueEditing(this.ctx, this.library, this.store, this.playback);

  final AppContext ctx;
  final LibraryStore library;
  final SessionStore store;
  final PlaybackController playback;

  AppState get state => ctx.state;

  Future<void> addToQueue(Track track) async {
    if (state.queue.any((queued) => recommendationTracksMatch(queued, track))) {
      return;
    }
    await library.remember(track);
    // Recheck after persistence: concurrent enqueue calls may finish together.
    if (state.queue.any((queued) => recommendationTracksMatch(queued, track))) {
      return;
    }
    state.queue.add(track);
    state.manualQueuedIds.add(track.id);
    if (state.personalDjActive) {
      state.personalDjSeenKeys.addAll(recommendationTrackKeys(track));
    }
    if (state.queueIndex < 0) state.queueIndex = 0;
    await store.saveQueue();
    ctx.notify();
  }

  /// Inserts [track] right after the current one, FIFO among play-next calls.
  Future<void> playNext(Track track) async {
    if (state.queue.isEmpty ||
        state.queueIndex < 0 ||
        state.queueIndex >= state.queue.length) {
      return addToQueue(track);
    }
    bool matches(Track queued) => recommendationTracksMatch(queued, track);
    if (state.queue.indexWhere(matches) == state.queueIndex) return;
    if (!state.queue.any(matches)) await library.remember(track);
    // Recheck after persistence: the queue may have changed meanwhile.
    if (state.queueIndex < 0 || state.queueIndex >= state.queue.length) {
      return addToQueue(track);
    }
    final currentId = state.queue[state.queueIndex].id;
    if (state.playNextAnchorId != currentId) {
      state.playNextAnchorId = currentId;
      state.playNextCount = 0;
    }
    var moved = track;
    final from = state.queue.indexWhere(matches);
    if (from == state.queueIndex) return;
    if (from >= 0) {
      moved = state.queue.removeAt(from);
      if (from < state.queueIndex) {
        state.queueIndex--;
      } else if (from <= state.queueIndex + state.playNextCount) {
        state.playNextCount--;
      }
      state.shuffleHistory.clear();
      state.shufflePlayed
        ..clear()
        ..add(state.queueIndex);
    } else {
      final insertAt = state.queueIndex + 1 + state.playNextCount;
      for (var i = 0; i < state.shuffleHistory.length; i++) {
        if (state.shuffleHistory[i] >= insertAt) {
          state.shuffleHistory[i]++;
        }
      }
      final shifted = state.shufflePlayed
          .map((i) => i >= insertAt ? i + 1 : i)
          .toList();
      state.shufflePlayed
        ..clear()
        ..addAll(shifted);
    }
    state.queue.insert(state.queueIndex + 1 + state.playNextCount, moved);
    state.manualQueuedIds.add(moved.id);
    state.playNextCount++;
    if (state.personalDjActive) {
      state.personalDjSeenKeys.addAll(recommendationTrackKeys(moved));
    }
    await store.saveQueue();
    ctx.notify();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    final currentRemoved = index == state.queueIndex;
    state.queue.removeAt(index);
    if (index < state.queueIndex || state.queueIndex >= state.queue.length) {
      state.queueIndex--;
    }
    state.shuffleHistory.clear();
    state.shufflePlayed.clear();
    if (currentRemoved) {
      state.resumePosition = Duration.zero;
      if (state.queue.isEmpty) {
        state.queueIndex = -1;
        await playback.stopPlayback();
      } else {
        state.queueIndex = index.clamp(0, state.queue.length - 1);
        await playback.playCurrent();
      }
    }
    await store.saveQueue();
    ctx.notify();
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= state.queue.length ||
        newIndex < 0 ||
        newIndex > state.queue.length) {
      return;
    }
    final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
    final item = state.queue.removeAt(oldIndex);
    state.queue.insert(target, item);
    if (state.queueIndex == oldIndex) {
      state.queueIndex = target;
    } else if (oldIndex < state.queueIndex && target >= state.queueIndex) {
      state.queueIndex--;
    } else if (oldIndex > state.queueIndex && target <= state.queueIndex) {
      state.queueIndex++;
    }
    state.shuffleHistory.clear();
    state.shufflePlayed
      ..clear()
      ..add(state.queueIndex);
    await store.saveQueue();
    ctx.notify();
  }

  void setShuffle(bool value) {
    state.shuffle = value;
    state.shuffleHistory.clear();
    state.shufflePlayed
      ..clear()
      ..add(state.queueIndex);
    unawaited(ctx.preferences.setBool('shuffle', value));
    ctx.notify();
  }

  void cycleRepeat() {
    state.repeat =
        RepeatMode.values[(state.repeat.index + 1) % RepeatMode.values.length];
    unawaited(ctx.preferences.setString('repeat', state.repeat.name));
    ctx.notify();
  }

  Future<void> toggleFavorite(Track track) async {
    try {
      final selected = !state.favoriteIds.contains(track.id);
      await library.remember(track, addToLibrary: selected);
      await ctx.database.setFavorite(track.id, selected);
      if (selected) {
        state.favoriteIds.add(track.id);
        state.onTrackSaved?.call(track, null);
      } else {
        state.favoriteIds.remove(track.id);
      }
      ctx.notify();
    } catch (exception) {
      ctx.report(exception);
    }
  }
}
