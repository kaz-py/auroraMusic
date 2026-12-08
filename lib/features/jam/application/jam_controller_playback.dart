import 'dart:async';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';

/// Playback of the host and the playback side of guests.
extension JamControllerPlayback on JamController {
  /// "Play now": optional, the host can also just let it play on its own.
  Future<void> play(JamQueueEntry entry) => runGuarded(() async {
    if (!service.isHost) {
      throw const JamException('El anfitrión controla la reproducción.');
    }
    failStreak = 0;
    await playEntry(entry);
  });

  Future<void> playEntry(JamQueueEntry entry, {int startMs = 0}) async {
    if (!service.isHost || disposed) return;
    hostLoading = true;
    ended = false;
    try {
      await bridge.enable();
      final state = JamPlayback(
        sequence: (service.playback?.sequence ?? 0) + 1,
        entryId: entry.id,
        isPlaying: true,
        positionMs: startMs,
        serverTimeMs: service.clock().millisecondsSinceEpoch,
      );
      await bridge.apply(state);
      if (bridge.failedEntryId == entry.id) {
        // No audio for this track on the host: move to the next one.
        skipped.add(entry.id);
        final upcoming = failStreak++ < JamController.maxFailSkips
            ? _nextEntry(after: entry.id)
            : null;
        hostLoading = false;
        if (upcoming != null) {
          await playEntry(upcoming);
        } else {
          ended = true;
        }
        return;
      }
      failStreak = 0;
      publish(entryId: entry.id, playing: true);
    } finally {
      hostLoading = false;
    }
  }

  Future<void> togglePlayback() => runGuarded(() async {
    if (!service.isHost) {
      if (!canPause) throw JamException('Lo controla $hostName.');
      service.requestPlayPause(!(service.playback?.isPlaying ?? false));
      return;
    }
    if (!bridge.enabled) return;
    if (app.audio.isPlaying) {
      await app.audio.pause();
    } else {
      await app.audio.play();
    }
    publish();
  });

  Future<void> seek(Duration position) => runGuarded(() async {
    if (!service.isHost || !bridge.enabled) return;
    await app.audio.seek(position);
    publish();
  });

  Future<void> next() async {
    if (!service.isHost) {
      try {
        if (!canSkip) throw JamException('Lo controla $hostName.');
        service.skip();
      } on JamException catch (failure) {
        error = friendly(failure);
        notifyChanged();
      }
      return;
    }
    var upcoming = _nextEntry();
    if (upcoming == null && service.rules.autoplay) {
      service.promoteSuggested();
      upcoming = _nextEntry();
      if (upcoming == null) {
        topUpBackoff = null;
        await topUp();
        upcoming = _nextEntry();
      }
    }
    if (upcoming != null) {
      failStreak = 0;
      await playEntry(upcoming);
    } else {
      ended = true;
      await app.audio.pause();
      publish();
    }
  }

  JamQueueEntry? _nextEntry({String? after}) {
    after ??= service.playback?.entryId ?? bridge.currentEntryId;
    final current = service.queue.indexWhere((entry) => entry.id == after);
    for (var i = current + 1; i < service.queue.length; i++) {
      final e = service.queue[i];
      if (e.playable &&
          !skipped.contains(e.id) &&
          (service.rules.autoplay || e.status != JamEntryStatus.suggested)) {
        return e;
      }
    }
    return null;
  }

  /// Publishes the host playback state; online it avoids repeating what guests
  /// can already compute (each publication is multiplied by every guest on the
  /// server: it was the biggest Realtime quota spender).
  void publish({String? entryId, bool? playing}) {
    final entry = entryId ?? bridge.currentEntryId;
    final isPlaying =
        playing ?? (app.audio.isPlaying && !app.audio.isBuffering);
    final position = app.audio.position.inMilliseconds;
    final now = DateTime.now();
    final last = lastPublished;
    if (service.isRemote &&
        last != null &&
        last.entry == entry &&
        last.playing == isPlaying &&
        now.difference(last.at) < JamController.publishKeyframe) {
      final predicted =
          last.position +
          (isPlaying ? now.difference(last.at).inMilliseconds : 0);
      if ((position - predicted).abs() < 800) return;
    }
    lastPublished = (
      entry: entry,
      playing: isPlaying,
      position: position,
      at: now,
    );
    service.publishPlayback(
      entryId: entry,
      playing: isPlaying,
      positionMs: position,
    );
  }

  void startHostTimer() {
    broadcastTimer?.cancel();
    broadcastTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (bridge.enabled && !hostLoading && service.isHost) publish();
      if (service.isHost) autoplay();
    });
  }

  /// Guest in "Listening" mode: it plays on its own, without pressing
  /// anything.
  Future<void> listenToHost() async {
    if (listening) return;
    listening = true;
    try {
      final first = !bridge.enabled;
      await bridge.enable();
      if (first) {
        try {
          service.announceListening(true);
        } on JamException {
          // Reported on the next change.
        }
      }
      final state = service.playback;
      if (state != null && service.mode == JamMode.synchronized && !optOut) {
        await bridge.apply(state);
      }
    } catch (_) {
    } finally {
      listening = false;
    }
  }

  /// Host "Listening" with nothing playing: starts the current track or the
  /// next one in the queue on its own (empty queue starts when something is
  /// added; no Play needed).
  void autostart() {
    if (!service.isHost ||
        service.mode != JamMode.synchronized ||
        hostLoading ||
        disposed) {
      return;
    }
    if (!(ended || bridge.currentEntryId == null)) return;
    final state = service.playback;
    final current = service.queue
        .where((e) => e.id == state?.entryId && !skipped.contains(e.id))
        .firstOrNull;
    final resume = current != null && !ended;
    final target = resume ? current : _nextEntry(after: state?.entryId);
    if (target == null) return;
    hostLoading = true; // avoids double starts until playEntry takes over
    unawaited(playEntry(target, startMs: resume ? state!.positionMs : 0));
  }
}
