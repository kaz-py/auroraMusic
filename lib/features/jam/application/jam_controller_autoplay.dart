import 'dart:async';
import 'package:aurora_music/features/sources/data/innertube_source.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_controller_wire.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_suggestions.dart';

/// Suggestions and host autoplay: keeps the group queue topped up without
/// ever leaving it empty.
extension JamControllerAutoplay on JamController {
  /// Jam autoplay (on by default). Only the host changes it.
  Future<void> setAutoplay(bool on) => runGuarded(() async {
    await service.setRules(service.rules.copyWith(autoplay: on));
    if (on) autoplay();
  });

  /// Each device computes ITS suggestions with ITS profile and publishes only
  /// public tracks (max. 5 every 60 s). No profile data leaves the device.
  void startSuggestions() {
    suggestTimer?.cancel();
    nextRefreshAt = null;
    cancelAddRequested = false;
    unawaited(refreshSuggestions());
    suggestTimer = Timer.periodic(
      jamSuggestionsInterval + const Duration(seconds: 5),
      (_) => unawaited(refreshSuggestions()),
    );
  }

  /// At most one publication per minute; an earlier one is deferred.
  Future<void> refreshSuggestions() async {
    if (suggesting || !service.connected || disposed) return;
    final wait = nextRefreshAt?.difference(DateTime.now());
    if (wait != null && wait > Duration.zero) {
      refreshLater ??= Timer(wait, () {
        refreshLater = null;
        unawaited(refreshSuggestions());
      });
      return;
    }
    nextRefreshAt = DateTime.now().add(
      jamSuggestionsInterval + const Duration(seconds: 2),
    );
    suggesting = true;
    try {
      final items = await _adapter().build(current: app.nowTrack);
      if (items.isNotEmpty && service.connected) {
        service.publishSuggestions(items);
      }
    } on JamException {
      // Rate limit or disabled permission: retried on the next cycle.
    } catch (_) {
    } finally {
      suggesting = false;
    }
  }

  /// Autoplay: with fewer than [minAhead] tracks ahead, promotes suggestions.
  void autoplay() {
    if (!service.isHost || !service.connected || !service.rules.autoplay) {
      return;
    }
    if (service.upcomingQueued >= JamController.minAhead) return;
    if (service.promoteSuggested(target: JamController.minAhead) == 0) {
      unawaited(refreshSuggestions());
    }
    unawaited(topUp());
  }

  /// Keeps at least [minAhead] tracks ahead: group suggestions, suggestion
  /// engine, library, unplayed favourites and, at the end, repeat what
  /// already played. Never leaves the queue empty even if the engine fails or
  /// is slow.
  Future<void> topUp() async {
    if (toppingUp ||
        disposed ||
        !service.isHost ||
        !service.connected ||
        !service.rules.autoplay ||
        service.upcomingQueued >= JamController.minAhead) {
      return;
    }
    final wait = topUpBackoff?.difference(DateTime.now());
    if (wait != null && wait > Duration.zero) return;
    toppingUp = true;
    final start = service.upcomingQueued;
    int short() => JamController.minAhead - service.upcomingQueued;
    try {
      service.promoteSuggested(target: JamController.minAhead);
      if (short() > 0) {
        try {
          final items = await _adapter(
            count: 20,
          ).build(current: app.nowTrack).timeout(topUpTimeout);
          service.addAutoplay([for (final i in items) i.track], need: short());
        } catch (_) {
          // Slow engine, no network or error: the local fallback continues.
        }
      }
      final recent = <String>{};
      for (final t in app.recentTracks.take(20)) {
        try {
          recent.addAll(JamTrack.fromTrack(t).keys);
        } on JamException {
          continue;
        }
      }
      bool fresh(JamTrack t) => !t.keys.any(recent.contains);
      final library = jamWireTracks(this, [...app.queue, ...app.tracks]);
      if (short() > 0) {
        service.addAutoplay(library.where(fresh).toList(), need: short());
      }
      if (short() > 0) {
        final favorites = jamWireTracks(
          this,
          app.tracks.where((t) => app.favoriteIds.contains(t.id)),
        );
        service.addAutoplay(
          [...favorites.where(fresh), ...favorites.where((t) => !fresh(t))],
          need: short(),
          repeat: true,
        );
      }
      if (short() > 0) {
        service.addAutoplay(
          [...library, for (final e in service.queue) e.track],
          need: short(),
          repeat: true,
        );
      }
    } finally {
      toppingUp = false;
    }
    // Nothing to add (empty library): retried in a few seconds. A repertoire
    // shorter than [minAhead] is not a failure: it only waits if nothing was
    // added and the queue is really short.
    topUpBackoff =
        service.upcomingQueued <= start &&
            service.upcomingQueued < JamController.maxFailSkips
        ? DateTime.now().add(const Duration(seconds: 10))
        : null;
  }

  JamSuggestionAdapter _adapter({int count = jamSuggestionsPerPerson}) =>
      suggestionAdapter?.call() ?? _defaultAdapter(count);

  JamSuggestionAdapter _defaultAdapter(int count) => JamSuggestionAdapter(
    api: app.suggestionsApi,
    taste: () => app.selfTaste,
    mode: app.djMode,
    count: count,
    related: (track) {
      final source = app.source;
      final id = track.id.startsWith('yt:') ? track.id.substring(3) : null;
      return source is InnerTubeSource && id != null
          ? source.related(id)
          : Future.value(const []);
    },
    seeds: () => app.recentTracks,
    favorites: () => [
      for (final t in app.tracks)
        if (app.favoriteIds.contains(t.id)) t,
    ],
    local: () => app.queue,
    rank: app.rankForJam,
  );
}
