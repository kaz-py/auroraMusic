import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_peer.dart';
import 'package:aurora_music/features/jam/application/jam_suggestions.dart';
import 'package:aurora_music/features/jam/data/transport/jam_hub.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:aurora_music/features/jam/application/jam_service_wire.dart';

export 'package:aurora_music/features/jam/application/jam_service_add.dart';
export 'package:aurora_music/features/jam/application/jam_service_avatars.dart';
export 'package:aurora_music/features/jam/application/jam_service_broadcast.dart';
export 'package:aurora_music/features/jam/application/jam_service_commands.dart';
export 'package:aurora_music/features/jam/application/jam_service_handoff.dart';
export 'package:aurora_music/features/jam/application/jam_service_host.dart';
export 'package:aurora_music/features/jam/application/jam_service_join.dart';
export 'package:aurora_music/features/jam/application/jam_service_lifecycle.dart';
export 'package:aurora_music/features/jam/application/jam_service_moderation.dart';
export 'package:aurora_music/features/jam/application/jam_service_queue.dart';
export 'package:aurora_music/features/jam/application/jam_service_remote.dart';
export 'package:aurora_music/features/jam/application/jam_service_wire.dart';

/// Host owns every mutation. Participant commands never carry playback/provider
/// credentials.
///
/// The state and lifecycle live here; protocol handling, queue mutation,
/// avatars, online mode and background behaviour are split into sibling
/// `jam_service_*.dart` files as extensions on this class. Members documented
/// as internal are shared with those files only.
class JamService extends ChangeNotifier {
  JamService({
    DateTime Function()? clock,
    this.allowLoopback = false,
    this.lanPort = jamLanPort,
  }) : clock = clock ?? DateTime.now;

  /// Fixed so a firewall rule can allow it; any free port when it is taken.
  static const jamLanPort = 47891;
  final int lanPort;
  final DateTime Function() clock;
  final bool allowLoopback;
  JamConnection connection = JamConnection.idle;
  JamMode mode = JamMode.queueOnly;
  JamInvite? invite;
  String participantId = 'host';
  String? error;
  int revision = 0;
  int clockOffsetMs = 0;
  int? roundTripMs;
  List<JamQueueEntry> queue = [];
  List<JamParticipant> participants = [];

  /// Avatars validated by participant id (the same byte instance is kept so
  /// the image cache decodes them only once).
  final Map<String, Uint8List> avatars = {};

  /// Profile picture of this device; it is presented when joining.
  Uint8List? localAvatar;

  JamPlayback? playback;
  Future<void> Function()? onSkip;
  Future<void> Function(bool play)? onPlayPause;
  JamRules rules = const JamRules();

  /// Waits for Realtime to recover the host channel on its own after returning
  /// to the foreground before reopening it.
  Duration hubRecoveryDelay = const Duration(seconds: 10);

  // --- Internal state shared with the sibling jam_service_*.dart files ----

  /// Generation counter that invalidates in-flight asynchronous connects.
  int generation = 0;

  /// Set once [dispose] has run; no more notifications are emitted.
  bool disposed = false;

  /// Whether the app is in the background.
  bool background = false;

  /// Name this device announces when joining.
  String localName = '';

  /// Client peer when connected as a guest (LAN or online).
  JamPeer? client;
  HttpClient? httpClient;
  HttpServer? server;
  Timer? expiryTimer, pingTimer, probeTimer;

  /// Sockets of connected guests while hosting (LAN or online hub).
  final Map<String, JamPeer> sockets = {};

  /// Resume secrets per participant id (LAN reconnections).
  final Map<String, String> resumeTokens = {};

  /// Resume secret handed to this guest by the host.
  String? resumeToken;

  /// Sliding-window request timestamps per participant id.
  final Map<String, List<DateTime>> rates = {};

  /// Participant ids whose upgrade is being processed.
  final Set<String> joiningIds = {};
  final Map<int, int> pings = {};

  /// Guests that announced avatar support; only they receive avatar frames.
  final Set<String> avatarPeers = {};
  bool avatarProbe = false, hostLacksAvatar = false;
  int pendingUpgrades = 0;

  /// Online transport session (null in LAN mode).
  JamTransport? transport;
  JamHubHost? hub;
  JamRoomInfo? room;
  String uid = '';
  Timer? beatTimer, retryTimer, hostLostTimer;
  int retryAttempt = 0;
  bool stopRetry = false;
  String? lastErrorCode;
  bool handingOff = false;
  Timer? hubWatch;
  final Map<String, List<JamSuggestion>> suggestions = {};
  final Map<String, DateTime> lastSuggest = {};
  final Set<String> skipVotes = {};

  bool get isRemote => transport != null;
  bool get isHost => connection == JamConnection.hosting;
  bool get inBackground => background;
  bool get connected => isHost || connection == JamConnection.connected;

  /// Connection lost but the Jam is still ours: it reconnects on its own.
  bool get reconnecting =>
      connection == JamConnection.disconnected &&
      invite != null &&
      !stopRetry &&
      !disposed;
  JamParticipant? get me =>
      participants.where((p) => p.id == participantId).firstOrNull;
  Uint8List? avatarOf(String id) => avatars[id];

  String participantName(String id) =>
      participants.where((p) => p.id == id).firstOrNull?.name ?? 'Participante';
  static const connectionHelp =
      'No se pudo conectar. Comprueba la misma red Wi-Fi, el aislamiento del router y el permiso de firewall de Aurora.';

  static Future<List<String>> localAddresses() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    return interfaces
        .expand((i) => i.addresses)
        .map((a) => a.address)
        .where((a) => isJamAddress(a))
        .toSet()
        .toList();
  }

  JamConnection _loggedConnection = JamConnection.idle;

  void logState(String event) {
    debugPrint('[aurora.jam] ${connection.name} $event');
  }

  /// Notifies listeners unless the service has been disposed.
  void notifyChanged() {
    if (disposed) return;
    if (_loggedConnection != connection) {
      logState('previous=${_loggedConnection.name}');
      _loggedConnection = connection;
    }
    notifyListeners();
  }

  Future<void> close() async {
    ++generation;
    expiryTimer?.cancel();
    pingTimer?.cancel();
    probeTimer?.cancel();
    hubWatch?.cancel();
    pings.clear();
    final server = this.server;
    this.server = null;
    final client = this.client;
    this.client = null;
    if (client != null && client.isOpen) {
      jamSendTo(client, jsonEncode({'kind': 'leave'}));
    }
    if (isHost) {
      for (final socket in sockets.values) {
        if (socket.isOpen) jamSendTo(socket, jsonEncode({'kind': 'closed'}));
      }
    }
    await closeRemoteSession();
    final openSockets = [...sockets.values];
    sockets.clear();
    connection = JamConnection.closed;
    mode = JamMode.queueOnly;
    invite = null;
    resumeToken = null;
    resumeTokens.clear();
    rates.clear();
    suggestions.clear();
    lastSuggest.clear();
    joiningIds.clear();
    queue = [];
    participants = [];
    avatars.clear();
    avatarPeers.clear();
    playback = null;
    revision = 0;
    clockOffsetMs = 0;
    roundTripMs = null;
    httpClient?.close(force: true);
    httpClient = null;
    await Future.wait([
      if (client != null) client.close(),
      ...openSockets.map((socket) => socket.close()),
    ]);
    await server?.close(force: true);
    notifyChanged();
  }

  /// Closes the online transport session, leaving the room when hosting.
  Future<void> closeRemoteSession() async {
    final transport = this.transport, room = this.room, hub = this.hub;
    beatTimer?.cancel();
    retryTimer?.cancel();
    hostLostTimer?.cancel();
    hostLostTimer = null;
    hubWatch?.cancel();
    this.hub = null;
    this.room = null;
    this.transport = null;
    skipVotes.clear();
    retryAttempt = 0;
    lastErrorCode = null;
    if (hub != null && connection == JamConnection.hosting) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await hub?.close();
    if (transport != null && room != null) {
      final wasHost = connection == JamConnection.hosting;
      try {
        await (wasHost
            ? transport.closeRoom(room.code)
            : transport.leave(room.code));
      } catch (_) {}
    }
  }

  /// Maps a transport failure to the user message and remembers its code.
  String remoteErrorOf(Object failure) {
    if (failure is JamRemoteException) {
      lastErrorCode = failure.code;
      return failure.message;
    }
    return failure is JamException
        ? failure.message
        : jamRemoteMessage('network');
  }

  @override
  void dispose() {
    disposed = true;
    unawaited(close());
    super.dispose();
  }
}
