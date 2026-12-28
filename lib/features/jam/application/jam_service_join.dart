import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_peer.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/data/transport/jam_hub.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_jam_channel.dart';

/// Guest side: joining, reconnecting and the client-side wire handling.
extension JamServiceJoin on JamService {
  Future<void> join(JamInvite session, {required String name}) async {
    // Revalidate constructed invitations too; URLs/hostnames never reach the
    // transport.
    session = JamInvite.decode(
      session.encode(),
      allowLoopback: allowLoopback,
      now: clock(),
    );
    name = jamText(name, max: 32);
    await close();
    invite = session;
    localName = name;
    resumeToken = null;
    participantId = '';
    await reconnect();
  }

  Future<void> joinRemote(
    JamTransport transport,
    String input, {
    required String name,
  }) async {
    if (!transport.available) {
      throw JamException(
        transport.unavailableReason ?? 'Jam en línea no disponible.',
      );
    }
    final code = jamRemoteCodeFrom(input);
    if (code == null) {
      throw const JamException('El código debe tener 6 u 8 letras o números.');
    }
    final clean = jamCleanName(name);
    await close();
    stopRetry = false;
    this.transport = transport;
    invite = JamInvite.remote(
      code: code,
      expiresAt: clock().add(const Duration(hours: 12)),
    );
    localName = clean;
    participantId = '';
    try {
      await reconnect();
    } on JamException {
      // An invalid code or a full room is not retried.
      if (terminalError) {
        final message = error;
        await close();
        error = message;
        notifyChanged();
      }
      rethrow;
    }
  }

  Future<void> reconnect() async {
    final session = invite;
    if (session == null || !session.isValidAt(clock())) {
      throw const JamException(
        'La invitación de Jam venció. Solicita un QR nuevo.',
      );
    }
    retryTimer?.cancel();
    final generation = ++this.generation;
    final ready = Completer<void>();
    avatarProbe = hostLacksAvatar = false;
    error = null;
    connection = JamConnection.disconnected;
    notifyChanged();
    try {
      await client?.close();
      httpClient?.close(force: true);
      final JamPeer socket = transport != null
          ? await _remotePeer(session)
          : await _lanPeer(session);
      if (disposed || generation != this.generation) {
        await socket.close();
        return;
      }
      client = socket;
      if (background && socket is JamGuestPeer) socket.pause();
      socket.listen(
        (message) {
          if (disposed || generation != this.generation) return;
          try {
            final data = jamDecodeMessage(message, maxBytes: 1024 * 1024);
            switch (data['kind']) {
              case 'welcome':
                jamKeys(data, {'kind', 'participantId', 'resumeToken'});
                final id = jamIdentifier(data['participantId']);
                final resume = jamIdentifier(data['resumeToken']);
                if (id == 'host' ||
                    (transport == null && resume.length != 43)) {
                  throw const JamException('Identidad inválida.');
                }
                participantId = id;
                resumeToken = resume;
              case 'state':
                _snapshot(data);
                if (participantId.isEmpty ||
                    !participants.any((p) => p.id == participantId)) {
                  throw const JamException('Participante ausente.');
                }
                connection = JamConnection.connected;
                if (!ready.isCompleted) ready.complete();
                notifyChanged();
              case 'pong':
                jamKeys(data, {'kind', 'sent', 'serverTimeMs'});
                avatarProbe = false;
                final sent = jamInt(data['sent'], max: 8640000000000000);
                final before = pings.remove(sent);
                if (before != null) {
                  final after = clock().millisecondsSinceEpoch;
                  final roundTrip = after - before;
                  if (roundTrip >= 0 && roundTrip < 10000) {
                    roundTripMs = roundTrip;
                    clockOffsetMs =
                        jamInt(data['serverTimeMs'], max: 8640000000000000) -
                        (before + roundTrip ~/ 2);
                    notifyChanged();
                  }
                }
              case 'playback':
                jamKeys(data, {'kind', 'playback'});
                final state = JamPlayback.fromJson(data['playback']);
                if (state.entryId != null &&
                    !queue.any((entry) => entry.id == state.entryId)) {
                  throw const JamException('Pista de reproducción inválida.');
                }
                if (playback == null || state.sequence >= playback!.sequence) {
                  playback = state;
                }
                notifyChanged();
              case 'avatar':
                jamKeys(data, {'kind', 'id', 'data'});
                final who = jamIdentifier(data['id']);
                if (data['data'] == '') {
                  avatars.remove(who);
                } else {
                  final bytes = jamAvatarFromBase64(data['data']);
                  if (bytes != null) avatars[who] = bytes;
                }
                notifyChanged();
              case 'kicked':
                jamKeys(data, {'kind'});
                endRemote('Te expulsaron de la Jam.');
              case 'handoff':
                jamKeys(data, {'kind', 'to', 'from'});
                receiveHandoffNotice(
                  jamIdentifier(data['to']),
                  jamIdentifier(data['from']),
                );
              case 'error':
                jamKeys(data, {'kind', 'code'});
                if (!{
                  'permissions',
                  'rate',
                  'full',
                  'invalid',
                  'limit',
                  'muted',
                }.contains(data['code'])) {
                  throw const JamException('Código de error inválido.');
                }
                if (avatarProbe && data['code'] == 'invalid') {
                  // Old host: it does not understand `avatar`; it is ignored
                  // silently.
                  avatarProbe = false;
                  hostLacksAvatar = true;
                  return;
                }
                error = jamCommandError(data['code']);
                notifyChanged();
              case 'closed':
                jamKeys(data, {'kind'});
                connection = JamConnection.closed;
                endRemote('El anfitrión cerró la Jam.');
              default:
                throw const JamException('Protocolo de Jam inválido.');
            }
          } catch (_) {
            error = 'La Jam recibió un mensaje inválido.';
            if (!ready.isCompleted) {
              ready.completeError(
                const JamException('La sesión no respondió correctamente.'),
              );
            }
            unawaited(socket.close(WebSocketStatus.policyViolation));
            notifyChanged();
          }
        },
        onError: (Object _) {
          if (generation == this.generation) {
            clientDisconnected();
            if (!ready.isCompleted) {
              ready.completeError(
                const JamException(JamService.connectionHelp),
              );
            }
          }
        },
        onDone: () {
          if (generation == this.generation) {
            clientDisconnected();
            if (!ready.isCompleted) {
              ready.completeError(
                const JamException(JamService.connectionHelp),
              );
            }
          }
        },
      );
      await ready.future.timeout(Duration(seconds: transport == null ? 5 : 12));
      pingTimer?.cancel();
      pingTimer = Timer.periodic(
        // WebRTC pings are peer-to-peer. Allow a missed pong before the 25 s timeout.
        Duration(seconds: transport == null ? 2 : 10),
        (_) => ping(),
      );
      sendMyAvatar();
      ping();
      retryAttempt = 0;
      lastErrorCode = null;
      hostLostTimer?.cancel();
      hostLostTimer = null;
    } catch (failure) {
      if (generation != this.generation || disposed) return;
      httpClient?.close(force: true);
      await client?.close();
      client = null;
      connection = JamConnection.disconnected;
      lastErrorCode = failure is JamRemoteException ? failure.code : null;
      error = failure is JamException
          ? failure.message
          : JamService.connectionHelp;
      notifyChanged();
      scheduleRetry();
      throw JamException(error!);
    }
  }

  Future<JamPeer> _lanPeer(JamInvite session) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    // A redirect can never leak authorization to another host or port.
    http.connectionFactory = (uri, proxyHost, proxyPort) {
      if (uri.host != session.address ||
          uri.port != session.port ||
          proxyHost != null) {
        throw const JamException('Destino de conexión de Jam inválido.');
      }
      return Socket.startConnect(
        InternetAddress(session.address),
        session.port,
      );
    };
    http.findProxy = (_) => 'DIRECT';
    httpClient = http;
    return WebSocketPeer(
      await WebSocket.connect(
        'ws://${session.address}:${session.port}/jam/${session.sessionId}',
        customClient: http,
        headers: {
          'Authorization': 'Bearer ${session.accessToken}',
          'X-Aurora-Name': Uri.encodeComponent(localName),
          if (resumeToken != null) ...{
            'X-Aurora-Participant': participantId,
            'X-Aurora-Resume': resumeToken!,
          },
        },
      ).timeout(const Duration(seconds: 6)),
    );
  }

  Future<JamPeer> _remotePeer(JamInvite session) async {
    final transport = this.transport!;
    final uid = await transport.signIn();
    final room = await transport.joinRoom(
      code: session.code,
      name: localName,
      device: remoteDeviceName(),
    );
    this.room = room;
    this.uid = uid;
    final channel = transport.openChannel(room.code, asHost: false);
    final sessionGeneration = generation;
    if (channel is WebRtcJamChannel) {
      channel.onAuthority = (previous, host, present) {
        if (disposed ||
            generation != sessionGeneration ||
            this.transport != transport) {
          return;
        }
        if (host == uid && !handingOff && participantId.isNotEmpty) {
          receiveHandoffNotice(uid, previous ?? this.room!.hostUid);
        } else if (host != uid) {
          this.room = JamRoomInfo(
            code: room.code,
            hostUid: host,
            expiresAt: room.expiresAt,
          );
          if (present) {
            hostLostTimer?.cancel();
            hostLostTimer = null;
          } else {
            hostLostTimer ??= Timer(
              const Duration(seconds: 60),
              claimAbandoned,
            );
          }
        }
      };
    }
    final guest = JamGuestPeer(
      transport: transport,
      channel: channel,
      code: room.code,
      uid: uid,
      hostUid: room.hostUid,
      name: localName,
      now: clock,
    );
    try {
      await guest.start();
    } catch (_) {
      await guest.close();
      rethrow;
    }
    startBeat();
    return guest;
  }

  void _snapshot(Map<String, dynamic> data) {
    jamKeys(data, {
      'kind',
      'revision',
      'mode',
      'queue',
      'participants',
      'playback',
      'rules',
    });
    final next = jamInt(data['revision']);
    if (next < revision) return;
    final rawQueue = data['queue'];
    final rawPeople = data['participants'];
    if (rawQueue is! List ||
        rawQueue.length > 200 ||
        rawPeople is! List ||
        rawPeople.length > 16 ||
        rawPeople.isEmpty ||
        !JamMode.values.any((v) => v.name == data['mode'])) {
      throw const JamException('Estado de Jam inválido.');
    }
    final entries = rawQueue.map(JamQueueEntry.fromJson).toList();
    final people = rawPeople.map(JamParticipant.fromJson).toList();
    if (entries.map((e) => e.id).toSet().length != entries.length ||
        people.map((p) => p.id).toSet().length != people.length ||
        !people.any((p) => p.id == 'host') ||
        entries.any((e) => !people.any((p) => p.id == e.addedBy))) {
      throw const JamException('Estado de Jam inválido.');
    }
    final state = data['playback'] == null
        ? null
        : JamPlayback.fromJson(data['playback']);
    if (state?.entryId != null &&
        !entries.any((entry) => entry.id == state!.entryId)) {
      throw const JamException('Pista de reproducción inválida.');
    }
    if (data['rules'] != null) rules = JamRules.fromJson(data['rules']);
    revision = next;
    queue = entries;
    participants = people;
    avatars.removeWhere((id, _) => !people.any((p) => p.id == id));
    mode = JamMode.values.firstWhere((v) => v.name == data['mode']);
    if (state != null &&
        (playback == null || state.sequence >= playback!.sequence)) {
      playback = state;
    }
  }

  void ping() {
    if (connection != JamConnection.connected) return;
    pings.clear();
    final sent = clock().millisecondsSinceEpoch;
    pings[sent] = sent;
    jamSendTo(client, jsonEncode({'kind': 'ping', 'sent': sent}));
  }

  void clientDisconnected() {
    pingTimer?.cancel();
    probeTimer?.cancel();
    final peer = client;
    if (peer is JamGuestPeer) {
      logState('guest lost reason=${peer.closeReason ?? 'channel'}');
      if (peer.channel case WebRtcJamChannel channel
          when channel.endedByServer) {
        transport = null;
        endRemote(channel.failure ?? 'La sesión de Jam terminó.');
        return;
      }
    }
    if (connection != JamConnection.closed) {
      connection = JamConnection.disconnected;
      error = isRemote ? remoteLostMessage() : JamService.connectionHelp;
      scheduleRetry();
    }
    notifyChanged();
  }

  void endRemote(String message) {
    stopRetry = true;
    connection = JamConnection.closed;
    error = message;
    invite = null;
    pingTimer?.cancel();
    retryTimer?.cancel();
    unawaited(closeRemoteSession());
    notifyChanged();
  }

  bool get terminalError =>
      lastErrorCode != null &&
      {
        'invalid',
        'expired',
        'full',
        'banned',
        'closed',
        'rate',
      }.contains(lastErrorCode);

  String remoteLostMessage() => hostGone
      ? 'El anfitrión se desconectó. Esperando su regreso…'
      : jamRemoteMessage('network');

  /// Reconnection with exponential backoff and jitter; never an aggressive
  /// loop.
  void scheduleRetry() {
    if (!isRemote || isHost || stopRetry || disposed || terminalError) {
      return;
    }
    if (invite == null || retryTimer?.isActive == true) return;
    final base = min(60, 1 << min(retryAttempt, 6));
    final wait = Duration(
      milliseconds: (base * 1000 * (0.5 + Random().nextDouble() / 2)).round(),
    );
    retryAttempt++;
    logState('guest retry $retryAttempt in ${wait.inMilliseconds}ms');
    retryTimer = Timer(wait, () {
      if (disposed || stopRetry || connection == JamConnection.closed) return;
      reconnect().catchError((Object _) {});
    });
    if (hostGone) {
      hostLostTimer ??= Timer(const Duration(seconds: 60), claimAbandoned);
    }
  }

  bool get hostGone =>
      (client is JamGuestPeer) &&
          (client as JamGuestPeer).closeReason == 'host' ||
      error?.contains('anfitrión se desconect') == true;

  /// Hands the Jam over to [id], then re-enters as a co-host guest.
  Future<void> transferHost(String id) async {
    requireHost();
    final target = participants
        .where((p) => p.id == id && p.connected)
        .firstOrNull;
    if (!isRemote || target == null || id == 'host') {
      throw const JamException('Elige a un invitado conectado.');
    }
    final activeGeneration = generation;
    await transport!.transferHost(room!.code, id);
    if (disposed || generation != activeGeneration || !isHost) return;
    final message = jsonEncode({'kind': 'handoff', 'to': id, 'from': uid});
    for (final peer in sockets.values) {
      jamSendTo(peer, message);
    }
    // Leave a moment so the notice goes out before closing the channel.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final code = room!.code;
    final link = transport!;
    final name = participants.firstWhere((p) => p.id == 'host').name;
    hub?.close().ignore();
    hub = null;
    sockets.clear();
    connection = JamConnection.disconnected;
    beatTimer?.cancel();
    room = null;
    // Re-enter as a guest (co-host according to the server).
    transport = link;
    invite = JamInvite.remote(
      code: code,
      expiresAt: clock().add(const Duration(hours: 12)),
    );
    localName = name;
    participantId = '';
    await reconnect();
  }
}
