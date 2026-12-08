import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/widgets.dart';
import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/queue/domain/queue_policy.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_suggestions.dart';
import 'package:aurora_music/features/jam/data/transport/jam_config.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:aurora_music/features/jam/data/transport/supabase_jam_transport.dart';
import 'package:aurora_music/features/jam/application/jam_playback_bridge.dart';
import 'package:aurora_music/features/jam/application/jam_controller_autoplay.dart';
import 'package:aurora_music/features/jam/application/jam_controller_playback.dart';
import 'package:aurora_music/features/jam/application/jam_controller_queue.dart';

export 'package:aurora_music/features/jam/application/jam_controller_autoplay.dart';
export 'package:aurora_music/features/jam/application/jam_controller_playback.dart';
export 'package:aurora_music/features/jam/application/jam_controller_queue.dart';
export 'package:aurora_music/features/jam/application/jam_controller_search.dart';
export 'package:aurora_music/features/jam/application/jam_service_lifecycle.dart'
    show JamServiceLifecycle;

/// Where a new Jam is opened.
enum JamHostMode { auto, online, lan }

class JamController extends ChangeNotifier with WidgetsBindingObserver {
  JamController({
    required this.app,
    JamService? service,
    this.transport,
    this.suggestionAdapter,
    this.topUpTimeout = const Duration(seconds: 8),
  }) : service = service ?? JamService() {
    bridge = JamPlaybackBridge(app: app, service: this.service);
    this.service.addListener(sessionChanged);
    bridge.addListener(notifyChanged);
    this.service.onSkip = next;
    this.service.onPlayPause = (play) async {
      if (play != app.audio.isPlaying) await togglePlayback();
    };
    completed = app.audio.completed.listen((_) {
      if (this.service.isHost && bridge.enabled) unawaited(next());
    });
    try {
      WidgetsBinding.instance.addObserver(this);
      observing = true;
    } catch (_) {
      // Without a binding (logic tests): [lifecycleChanged] can be called.
    }
  }
  bool observing = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      lifecycleChanged(state);

  /// Background (paused/hidden/detached) is not leaving the Jam: only the
  /// silence clocks are paused; on return everything is resynchronised.
  /// `inactive` is transient (dialogs, notification bar) and is ignored.
  void lifecycleChanged(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        service.appResumed();
        // On return, the guest resumes the host position.
        if (service.connected && !service.isHost) bridge.resync();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        service.appBackgrounded();
      case AppLifecycleState.inactive:
        break;
    }
  }

  final AppController app;
  JamTransport? transport;

  /// Injectable suggestion engine (tests); YouTube + local profile by default.
  final JamSuggestionAdapter Function()? suggestionAdapter;
  final Duration topUpTimeout;

  /// Online transport (Supabase); unavailable without --dart-define.
  JamTransport get remote =>
      transport ??= SupabaseJamTransport(JamSupabaseConfig.fromEnvironment);
  bool get remoteAvailable => app.online.enabled && remote.available;
  String? get remoteProblem => app.online.enabled
      ? remote.unavailableReason
      : 'La Jam por internet está desactivada temporalmente. Usa la Jam por '
            'red local (código QR).';
  Timer? suggestTimer, refreshLater, broadcastTimer;
  DateTime? nextRefreshAt;
  String? lastEntryId;
  bool suggesting = false, cancelAddRequested = false;

  /// Tracks ahead that the host always keeps in the queue.
  static const minAhead = kQueueLookahead;
  static const maxFailSkips = 5;

  // optOut: this guest chose not to listen; ended: the queue ran dry.
  bool optOut = false, ended = false, toppingUp = false;
  bool wasConnected = false, listening = false;
  int failStreak = 0;
  DateTime? topUpBackoff;
  final Set<String> skipped = {};

  /// "Add in batches" progress (long playlist); the UI listens to it.
  final ValueNotifier<JamAddProgress> addProgress = ValueNotifier(
    const JamAddProgress(),
  );

  // --- Stable API for the UI ----------------------------------------------
  /// Role and permissions of the current user in the Jam.
  bool get isHost => service.isHost;
  bool get active => service.connected;
  JamRole get role => service.me?.role ?? JamRole.guest;
  JamMode get mode => service.mode;
  JamPermissions get permissions =>
      service.me?.permissions ?? const JamPermissions();
  bool get muted => service.me?.muted ?? false;
  bool get canPause => isHost || permissions.pause;
  bool get canSkip => isHost || permissions.skip;

  /// Play/pause/skip (guests are routed to the host when allowed).
  bool get canControlPlayback => canPause || canSkip;
  bool get canAdd => active && !muted && (isHost || permissions.add);
  bool get canReorder => isHost || permissions.reorder;
  bool get canRemove => isHost || permissions.remove;
  String get hostName => service.participants
      .firstWhere(
        (p) => p.isHost,
        orElse: () => const JamParticipant(id: 'host', name: 'el anfitrión'),
      )
      .name;
  List<JamParticipant> get participants => service.participants;

  /// Suggestions from the whole group, interleaved (round-robin per person).
  List<GroupSuggestion> get groupSuggestions => service.groupSuggestions;

  /// Adds tracks to the Jam (implementation in `jam_controller_queue.dart`).
  /// Kept as an instance member so subclasses can override it.
  bool addTracks(List<Track> tracks, {JamAddMode mode = JamAddMode.end}) =>
      addTracksBatch(tracks, mode: mode);

  /// Jam autoplay (on by default). Only the host changes it.
  bool get autoplayEnabled => service.rules.autoplay;

  final JamService service;
  late final JamPlaybackBridge bridge;
  bool busy = false, searching = false;
  String? error;
  List<String> addresses = [];
  List<Track> results = [];
  StreamSubscription<void>? completed;
  int searchGeneration = 0;
  String resultsQuery = '';
  String? resultsToken;
  bool loadingMore = false;
  bool get hasMoreResults => resultsToken != null;
  bool disposed = false;
  bool hostLoading = false;

  /// Last published playback; online it avoids repeating what guests can
  /// already compute (each publication is multiplied by every guest on the
  /// server: it was the biggest Realtime quota spender).
  ({String? entry, bool playing, int position, DateTime at})? lastPublished;
  static const publishKeyframe = Duration(seconds: 10);

  Future<void> runGuarded(Future<void> Function() action) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyChanged();
    try {
      await action();
    } catch (failure) {
      error = failure is JamException
          ? failure.message
          : 'No se pudo completar la acción de Jam.';
    } finally {
      busy = false;
      notifyChanged();
    }
  }

  Future<void> loadAddresses() => runGuarded(() async {
    addresses = await JamService.localAddresses();
    if (addresses.isEmpty) {
      throw const JamException(
        'No encontramos una dirección privada. Conéctate a una red Wi-Fi o Ethernet.',
      );
    }
  });

  /// Effective name: the explicit one, else the profile name, else [fallback].
  String _nameOr(String? name, String fallback) {
    final given = name?.trim() ?? '';
    return given.isNotEmpty
        ? given
        : app.profileName.trim().isNotEmpty
        ? app.profileName.trim()
        : fallback;
  }

  /// Profile picture of [id]: the local one comes from the profile, the rest
  /// from the Jam.
  Uint8List? avatarOf(String id) =>
      id == service.participantId && app.profileAvatar != null
      ? app.profileAvatar
      : service.avatarOf(id);

  Future<void> host(String address, String? name) => runGuarded(() async {
    await _quietLocalPlayback();
    await bridge.disable();
    service.localAvatar = app.profileAvatar;
    await service.host(address: address, name: _nameOr(name, 'Anfitrión'));
    startHostTimer();
    startSuggestions();
    unawaited(_beginSession());
  });

  Future<void> hostOnline(String? name) => runGuarded(() async {
    await _quietLocalPlayback();
    await bridge.disable();
    service.localAvatar = app.profileAvatar;
    await service.hostRemote(remote, name: _nameOr(name, 'Anfitrión'));
    startHostTimer();
    startSuggestions();
    unawaited(_beginSession());
  });

  /// Creates the Jam if there is none yet: [JamHostMode.auto] opens it online
  /// when a server is available and, if not, on the local network. Returns
  /// whether it stays connected (otherwise the reason is in [error]). Used by
  /// the interface and the remote control API.
  Future<bool> startHosting({
    String? name,
    JamHostMode mode = JamHostMode.auto,
  }) async {
    if (service.connected) return true;
    final online = switch (mode) {
      JamHostMode.online => true,
      JamHostMode.lan => false,
      // Automatic: online only when a server is configured AND responds;
      // otherwise the local network (without waiting for a paused server or
      // its quota).
      JamHostMode.auto => remoteAvailable && await app.online.available(),
    };
    if (online) {
      if (!remoteAvailable) {
        error = remoteProblem ?? 'La Jam en línea no está disponible.';
        notifyChanged();
        return false;
      }
      if (!await app.online.available()) {
        error = _offlineMessage;
        notifyChanged();
        return false;
      }
      await hostOnline(name);
    } else {
      await loadAddresses();
      if (addresses.isNotEmpty) await host(addresses.first, name);
    }
    return service.connected;
  }

  /// When the Jam is created: "Listening" mode and an empty queue. The track
  /// that was playing is not added: music comes from what people add, a
  /// playlist or the "likes" it started with (added by whoever starts it).
  Future<void> _beginSession() async {
    optOut = false;
    ended = false;
    failStreak = 0;
    skipped.clear();
    lastPublished = null;
    try {
      service.setMode(JamMode.synchronized);
    } on JamException {
      // The mode was already correct.
    }
    autoplay();
    sessionChanged();
  }

  /// The Jam starts silent: whatever was playing in the player is paused.
  Future<void> _quietLocalPlayback() async {
    if (app.audio.isPlaying || app.audio.isBuffering) {
      await app.pausePlayback();
    }
  }

  static const _offlineMessage =
      'La Jam en línea no responde ahora (servidor pausado o sin conexión). '
      'Usa la Jam por red local (código QR); Aurora vuelve a probar sola.';

  Future<void> join(String code, String? name) => runGuarded(() async {
    optOut = false;
    final remoteCode = jamRemoteCodeFrom(code) != null;
    if (remoteCode && !await app.online.available()) {
      throw JamException(_offlineMessage);
    }
    await bridge.disable();
    service.localAvatar = app.profileAvatar;
    final who = _nameOr(name, 'Invitado');
    if (remoteCode) {
      await service.joinRemote(remote, code, name: who);
      startSuggestions();
    } else {
      await service.join(JamInvite.decode(code), name: who);
      startSuggestions();
    }
  });

  /// `aurora://jam/CODE` link received from the system (Android/Windows).
  Future<void> joinFromLink(String link, String name) {
    // The system link arrives with the generic name: the profile one wins.
    if (name.trim() == 'Invitado') name = '';
    final code = jamRemoteCodeFrom(link);
    if (code == null) {
      error = 'El enlace de Jam no es válido.';
      notifyChanged();
      return Future.value();
    }
    return join(code, name);
  }

  Future<void> reconnect() => runGuarded(service.reconnect);
  Future<void> leave() => runGuarded(() async {
    broadcastTimer?.cancel();
    suggestTimer?.cancel();
    refreshLater?.cancel();
    nextRefreshAt = null;
    cancelAddRequested = true;
    skipped.clear();
    ended = false;
    await service.close();
    await bridge.disable();
  });
  Future<void> setMode(JamMode mode) => runGuarded(() async {
    service.setMode(mode);
    if (mode == JamMode.queueOnly) {
      await bridge.disable();
    } else {
      ended = false;
      sessionChanged(); // resumes at the current position
    }
  });
  Future<void> setListening(bool listen) => runGuarded(() async {
    if (listen) {
      if (!service.connected || service.mode != JamMode.synchronized) {
        throw const JamException(
          'El anfitrión debe habilitar reproducción sincronizada.',
        );
      }
      optOut = false;
      await bridge.enable();
      bridge.resync();
      if (service.playback != null) await bridge.apply(service.playback!);
    } else {
      optOut = true;
      await bridge.disable();
    }
    try {
      service.announceListening(listen);
    } on JamException {
      // Without connection: it is reported on reconnection.
    }
  });

  /// Maps a command failure to the message shown to the user.
  String friendly(JamException failure) => failure.message == 'permissions'
      ? 'El anfitrión no habilitó ese permiso.'
      : failure.message == 'rate'
      ? 'Espera unos segundos antes de cambiar la cola.'
      : failure.message == 'limit'
      ? 'Llegaste al límite de canciones que puedes agregar.'
      : failure.message == 'muted'
      ? 'El anfitrión te silenció.'
      : failure.message == 'full'
      ? 'La cola compartida llegó al límite de 200 canciones.'
      : failure.message;

  void setPermissions(String id, JamPermissions permissions) {
    try {
      service.setPermissions(id, permissions);
    } on JamException catch (failure) {
      error = failure.message;
    }
    notifyChanged();
  }

  /// Reacts to every service change: suggestions, autoplay and host playback.
  void sessionChanged() {
    if (disposed) return;
    final entry = service.playback?.entryId;
    if (entry != lastEntryId) {
      lastEntryId = entry;
      if (entry != null && service.connected) {
        unawaited(refreshSuggestions()); // the track changed: new ideas
      }
    }
    autoplay();
    if (service.isHost &&
        service.isRemote &&
        !(broadcastTimer?.isActive ?? false)) {
      startHostTimer(); // after receiving the handoff
    }
    final conn = service.connection;
    if (conn == JamConnection.closed || conn == JamConnection.idle) {
      if (bridge.enabled) unawaited(bridge.disable());
    } else if (!service.isHost && service.connected) {
      // Reconnect: back to the host position without cooling down.
      if (!wasConnected) bridge.resync();
      if (service.mode == JamMode.queueOnly) {
        if (bridge.enabled) unawaited(bridge.disable());
      } else if (!optOut) {
        unawaited(listenToHost());
      }
    } else if (service.isHost &&
        bridge.enabled &&
        !hostLoading &&
        service.playback?.entryId == null &&
        bridge.currentEntryId != null) {
      ended = true;
      unawaited(app.audio.pause());
    }
    wasConnected = service.connected;
    autostart();
    notifyChanged();
  }

  void notifyChanged() {
    if (!disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (observing) WidgetsBinding.instance.removeObserver(this);
    disposed = true;
    searchGeneration++;
    broadcastTimer?.cancel();
    suggestTimer?.cancel();
    refreshLater?.cancel();
    addProgress.dispose();
    unawaited(completed?.cancel());
    service.removeListener(sessionChanged);
    bridge.removeListener(notifyChanged);
    service.dispose();
    bridge.dispose();
    super.dispose();
  }
}
